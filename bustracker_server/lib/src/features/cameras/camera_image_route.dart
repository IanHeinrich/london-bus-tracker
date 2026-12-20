import 'dart:io' show HttpDate;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/token_bucket.dart';
import 'package:bustracker_server/src/feeds/jamcam/camera_image_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'byte_range.dart';
import 'camera_asset_cache.dart';
import 'camera_index.dart';
import 'camera_placeholder.dart';

/// Serves traffic-camera stills and clips as plain GETs on the API server:
/// `/cams/<cameraId>.jpg` and `/cams/<cameraId>.mp4`. Everything outside
/// `/cams/` goes on to Serverpod untouched.
///
/// Add it before `pod.start()`; tests add it to the test pod.
void installCameraRoutes(Serverpod pod) =>
    pod.server.addMiddleware(_cameraMiddleware(pod));

Middleware _cameraMiddleware(Serverpod pod) =>
    (Handler next) => (Request request) {
      final segments = request.url.pathSegments;
      if (segments.isEmpty || segments.first != 'cams') return next(request);
      return CameraRoutes.shared.handle(request, pod).then(_exposed);
    };

/// [response] with the headers the web app reads cross-origin made
/// readable: the age from `Date`, `X-Camera-State`, `Retry-After` and the
/// range headers are hidden from a page on another origin otherwise.
Response _exposed(Response response) => response.copyWith(
  headers: response.headers.transform(
    (h) => h['access-control-expose-headers'] = [
      'Date, Last-Modified, X-Camera-State, Retry-After, Content-Range, '
          'Accept-Ranges',
    ],
  ),
);

/// The answers behind [installCameraRoutes], and the caches they come from.
///
/// Serverpod calls are POSTs, which Cloudflare does not cache, so stills
/// get a GET with cache headers: Cloudflare holds each for a minute and
/// only its misses reach us. Clips are reached on a hostname Cloudflare
/// does not proxy, so they carry only `max-age` and take byte ranges,
/// without which iOS Safari will not play them.
///
/// Every request names a camera id; one that is not an available camera
/// ([CameraIndex]) is refused without reaching TfL's bucket. Each client
/// is held to [Limits.cameraImages] and [Limits.cameraClips], and the
/// process to [Limits.cameraFetchesPerMinute] fetches from the bucket.
class CameraRoutes {
  CameraRoutes({CameraImageSource? source, DateTime Function()? clock})
    : this._(source ?? HttpCameraImageSource(), clock ?? utcNow);

  CameraRoutes._(CameraImageSource source, DateTime Function() clock)
    : this._withFetches(
        source,
        clock,
        TokenBucket(
          capacity: Limits.cameraFetchBurst,
          perMinute: Limits.cameraFetchesPerMinute,
          now: clock(),
        ),
      );

  CameraRoutes._withFetches(
    CameraImageSource source,
    DateTime Function() clock,
    TokenBucket fetches,
  ) : stills = CameraAssetCache(
        source: source,
        fetches: fetches,
        isPlaceholder: _isPlaceholderStillApart,
        maxEntries: Limits.cameraImageEntries,
        maxBytes: Limits.cameraImageBytes,
        maxFileBytes: Limits.cameraImageMaxBytes,
        clock: clock,
      ),
      clips = CameraAssetCache(
        source: source,
        fetches: fetches,
        isPlaceholder: isPlaceholderClip,
        maxEntries: Limits.cameraClipEntries,
        maxBytes: Limits.cameraClipBytes,
        maxFileBytes: Limits.cameraClipMaxBytes,
        clock: clock,
      );

  /// The process's routes, reading TfL's bucket. Tests replace it with one
  /// on a fake bucket and clock.
  static CameraRoutes shared = CameraRoutes();

  /// The latest still of each camera asked for.
  final CameraAssetCache stills;

  /// The latest clip of each camera asked for.
  final CameraAssetCache clips;

  static final RegExp _fileName = RegExp(r'^(\d{5}\.\d{5})\.(jpg|mp4)$');

  /// The answer to [request], whose path starts `/cams`.
  Future<Response> handle(Request request, Serverpod pod) async {
    if (request.method != Method.get && request.method != Method.head) {
      return Response(
        405,
        headers: Headers.build((h) => h['allow'] = ['GET, HEAD']),
      );
    }
    final segments = request.url.pathSegments;
    final match = segments.length == 2
        ? _fileName.firstMatch(segments[1])
        : null;
    if (match == null) return _unknown();
    final cameraId = match[1]!;
    final clip = match[2] == 'mp4';

    try {
      ClientLimits.shared.admitAddress(
        ClientAddress.of(request),
        clip ? Limits.cameraClips : Limits.cameraImages,
      );
    } on RateLimitedException catch (e) {
      return _retryLater(429, e.retryAfterSeconds);
    }

    final Uri? url;
    if (CameraIndex.shared.warm case final index?) {
      url = clip ? index.videoUrlOf(cameraId) : index.imageUrlOf(cameraId);
    } else {
      try {
        url = await pod.withSession(
          (session) => clip
              ? CameraIndex.shared.videoUrlOf(session, cameraId)
              : CameraIndex.shared.imageUrlOf(session, cameraId),
          enableLogging: false,
        );
      } on Exception {
        return _retryLater(503, 10);
      }
    }
    if (url == null) return _unknown();

    if (clip && (stills.fresh(cameraId)?.placeholder ?? false)) {
      return _placeholder();
    }
    final answer = await (clip ? clips : stills).get(cameraId, url);
    switch (answer) {
      case CameraAssetUnavailable(:final retryAfter):
        return _retryLater(503, (retryAfter.inMilliseconds / 1000).ceil());
      case CameraAssetHeld(:final asset) when asset.placeholder:
        return _placeholder();
      case CameraAssetHeld(:final asset, :final stale):
        return clip
            ? _clip(request, asset, stale: stale)
            : _still(request, asset, stale: stale);
    }
  }

  Response _still(
    Request request,
    HeldCameraAsset asset, {
    required bool stale,
  }) {
    final seconds = stale ? _staleSeconds : 60;
    final headers = Headers.build((h) {
      h.cacheControl = CacheControlHeader(
        publicCache: true,
        maxAge: seconds,
        sMaxAge: seconds,
      );
      if (asset.lastModified case final lastModified?) {
        h.lastModified = lastModified;
      }
    });
    if (_notModified(request, asset)) return Response(304, headers: headers);
    return Response.ok(
      headers: headers,
      body: Body.fromData(asset.bytes, mimeType: _jpeg),
    );
  }

  Response _clip(
    Request request,
    HeldCameraAsset asset, {
    required bool stale,
  }) {
    final bytes = asset.bytes;
    final length = bytes.length;
    Headers headers([String? contentRange]) => Headers.build((h) {
      h.cacheControl = CacheControlHeader(
        publicCache: true,
        maxAge: stale ? _staleSeconds : 60,
      );
      if (asset.lastModified case final lastModified?) {
        h.lastModified = lastModified;
      }
      h['accept-ranges'] = ['bytes'];
      if (contentRange != null) h['content-range'] = [contentRange];
    });
    if (_notModified(request, asset)) return Response(304, headers: headers());
    return switch (_rangeAsked(request, asset)) {
      null => Response.ok(
        headers: headers(),
        body: Body.fromData(bytes, mimeType: _mp4),
      ),
      UnsatisfiableRange() => Response(
        416,
        headers: headers('bytes */$length'),
      ),
      SatisfiableRange(:final start, :final end) => Response(
        206,
        headers: headers('bytes $start-$end/$length'),
        body: Body.fromData(
          Uint8List.sublistView(bytes, start, end + 1),
          mimeType: _mp4,
        ),
      ),
    };
  }

  /// The byte range asked for, when one applies; null to serve the whole
  /// file. A `Range` is ignored when an `If-Range` date is not the file's
  /// `Last-Modified` (or is an entity tag, since none are given out), so a
  /// range is never taken from a file that has changed.
  ByteRange? _rangeAsked(Request request, HeldCameraAsset asset) {
    final range = _header(request, 'range');
    if (range == null) return null;
    final ifRange = _header(request, 'if-range');
    if (ifRange != null) {
      final date = _parseDate(ifRange);
      final lastModified = asset.lastModified;
      if (date == null ||
          lastModified == null ||
          _seconds(lastModified) != _seconds(date)) {
        return null;
      }
    }
    return ByteRange.within(range, asset.bytes.length);
  }
}

/// How long a still or clip served past [Limits.cameraHeldFor], because the
/// bucket is failing, may be cached: soon asked for again.
const int _staleSeconds = 10;

const MimeType _jpeg = MimeType('image', 'jpeg');
const MimeType _mp4 = MimeType('video', 'mp4');

/// Whether the request's `If-Modified-Since` is no older than the file.
bool _notModified(Request request, HeldCameraAsset asset) {
  final lastModified = asset.lastModified;
  if (lastModified == null) return false;
  final since = _parseDate(_header(request, 'if-modified-since'));
  return since != null && _seconds(lastModified) <= _seconds(since);
}

/// Not an available camera, or not a camera file at all.
Response _unknown() => Response.notFound(
  headers: Headers.build((h) {
    h.cacheControl = CacheControlHeader(publicCache: true, maxAge: 300);
  }),
);

/// TfL is showing its "camera not available" placeholder.
Response _placeholder() => Response.notFound(
  headers: Headers.build((h) {
    h.cacheControl = CacheControlHeader(publicCache: true, maxAge: 60);
    h['x-camera-state'] = ['placeholder'];
  }),
);

Response _retryLater(int status, int seconds) => Response(
  status,
  headers: Headers.build((h) {
    h.retryAfter = RetryAfterHeader(delay: math.max(1, seconds));
    h.cacheControl = CacheControlHeader(noStore: true);
  }),
);

String? _header(Request request, String name) {
  final values = request.headers[name];
  if (values == null || values.isEmpty) return null;
  return values.join(',');
}

DateTime? _parseDate(String? value) {
  if (value == null) return null;
  try {
    return HttpDate.parse(value.trim());
  } on Exception {
    return null;
  }
}

/// [time] in whole seconds, as HTTP dates carry it.
int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

/// [isPlaceholderStill] on another isolate, so decoding a still never
/// holds up the live streams.
Future<bool> _isPlaceholderStillApart(Uint8List jpeg) =>
    Isolate.run(() => isPlaceholderStill(jpeg));
