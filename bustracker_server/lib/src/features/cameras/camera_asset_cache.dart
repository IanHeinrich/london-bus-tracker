import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/token_bucket.dart';
import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';

/// A camera's still or clip as last fetched.
class HeldCameraAsset {
  HeldCameraAsset({
    required this.bytes,
    required this.lastModified,
    required this.placeholder,
    required this.fetchedAt,
  });

  /// The file; empty for a [placeholder], which is never served.
  final Uint8List bytes;

  /// The bucket's `Last-Modified`, passed on as it was.
  final DateTime? lastModified;

  /// Whether the file is TfL's "camera not available" placeholder.
  final bool placeholder;

  /// When it was fetched, by the cache's clock.
  final DateTime fetchedAt;
}

/// What [CameraAssetCache.get] found.
sealed class CameraAssetAnswer {}

/// A file to answer with. [stale] when it is older than
/// [CameraAssetCache.heldFor] because the bucket is failing or the
/// process's fetches are spent.
final class CameraAssetHeld extends CameraAssetAnswer {
  CameraAssetHeld(this.asset, {required this.stale});

  final HeldCameraAsset asset;

  final bool stale;
}

/// Nothing to answer with: the bucket failed, or the process's fetches are
/// spent, and nothing recent enough is held. Worth asking again after
/// [retryAfter].
final class CameraAssetUnavailable extends CameraAssetAnswer {
  CameraAssetUnavailable(this.retryAfter);

  final Duration retryAfter;
}

/// The latest still, or clip, of each camera asked for, fetched from TfL's
/// JamCam bucket and held in memory.
///
/// A file is served for [heldFor] before it is fetched again. Callers asking
/// for one camera while it is being fetched share the fetch. A failed fetch
/// is not repeated for [failureMemory]; meanwhile, and whenever the
/// process's [fetches] are spent, a file up to [staleFor] old is served
/// instead. At most [maxEntries] files and [maxBytes] bytes are held, the
/// least recently asked for going first.
///
/// [isPlaceholder] runs once per fetch; a placeholder is held without its
/// bytes. When it throws, the file is refused as if the fetch had failed.
class CameraAssetCache {
  CameraAssetCache({
    required CameraImageSource source,
    required TokenBucket fetches,
    required FutureOr<bool> Function(Uint8List bytes) isPlaceholder,
    required this.maxEntries,
    required this.maxBytes,
    required this.maxFileBytes,
    DateTime Function()? clock,
    this.heldFor = Limits.cameraHeldFor,
    this.staleFor = Limits.cameraStaleFor,
    this.failureMemory = Limits.cameraFailureMemory,
  }) : _source = source,
       _fetches = fetches,
       _isPlaceholder = isPlaceholder,
       _clock = clock ?? utcNow;

  final int maxEntries;

  final int maxBytes;

  /// The largest file accepted from the bucket.
  final int maxFileBytes;

  final Duration heldFor;

  final Duration staleFor;

  final Duration failureMemory;

  final CameraImageSource _source;
  final TokenBucket _fetches;
  final FutureOr<bool> Function(Uint8List bytes) _isPlaceholder;
  final DateTime Function() _clock;

  /// Least recently asked for first.
  final LinkedHashMap<String, HeldCameraAsset> _held = LinkedHashMap();
  final Map<String, Future<CameraAssetAnswer>> _inFlight = {};

  /// When each camera's last fetch failed, oldest first.
  final LinkedHashMap<String, DateTime> _failedAt = LinkedHashMap();
  int _bytes = 0;

  /// Camera [cameraId]'s file, from [url] on the JamCam bucket when the one
  /// held is older than [heldFor].
  Future<CameraAssetAnswer> get(String cameraId, Uri url) {
    final now = _clock();
    final held = _held.remove(cameraId);
    if (held != null) {
      _held[cameraId] = held;
      if (ageOf(held.fetchedAt, now) < heldFor) {
        return Future.value(CameraAssetHeld(held, stale: false));
      }
    }
    final pending = _inFlight[cameraId];
    if (pending != null) return pending;
    final failedAt = _failedAt[cameraId];
    if (failedAt != null) {
      final since = now.difference(failedAt);
      if (!since.isNegative && since < failureMemory) {
        return Future.value(_fallback(cameraId, now, failureMemory - since));
      }
      _failedAt.remove(cameraId);
    }
    if (!_fetches.tryTake(now)) {
      return Future.value(_fallback(cameraId, now, _fetches.waitFor(now)));
    }
    // A block, not an arrow: `remove` returns this very future, which
    // whenComplete would wait for.
    final fetch = _fetch(cameraId, url).whenComplete(() {
      _inFlight.remove(cameraId);
    });
    return _inFlight[cameraId] = fetch;
  }

  /// Camera [cameraId]'s file when one fetched within [heldFor] is held,
  /// without fetching.
  HeldCameraAsset? fresh(String cameraId) {
    final held = _held[cameraId];
    if (held == null || ageOf(held.fetchedAt, _clock()) >= heldFor) return null;
    return held;
  }

  Future<CameraAssetAnswer> _fetch(String cameraId, Uri url) async {
    try {
      final file = await _source.fetch(url, maxBytes: maxFileBytes);
      final placeholder = await _isPlaceholder(file.bytes);
      final held = HeldCameraAsset(
        bytes: placeholder ? Uint8List(0) : file.bytes,
        lastModified: file.lastModified,
        placeholder: placeholder,
        fetchedAt: _clock(),
      );
      _failedAt.remove(cameraId);
      _store(cameraId, held);
      return CameraAssetHeld(held, stale: false);
    } on Object {
      // Errors too: a placeholder check that fails on another isolate
      // arrives as a RemoteError, and must be remembered like any failure.
      final now = _clock();
      _failedAt.remove(cameraId);
      _failedAt[cameraId] = now;
      while (_failedAt.length > maxEntries) {
        _failedAt.remove(_failedAt.keys.first);
      }
      return _fallback(cameraId, now, failureMemory);
    }
  }

  CameraAssetAnswer _fallback(String cameraId, DateTime now, Duration wait) {
    final held = _held[cameraId];
    if (held != null && ageOf(held.fetchedAt, now) < staleFor) {
      return CameraAssetHeld(held, stale: true);
    }
    return CameraAssetUnavailable(wait);
  }

  void _store(String cameraId, HeldCameraAsset held) {
    final previous = _held.remove(cameraId);
    if (previous != null) _bytes -= previous.bytes.length;
    _held[cameraId] = held;
    _bytes += held.bytes.length;
    while (_held.length > 1 &&
        (_held.length > maxEntries || _bytes > maxBytes)) {
      final oldest = _held.keys.first;
      _bytes -= _held.remove(oldest)!.bytes.length;
    }
  }
}
