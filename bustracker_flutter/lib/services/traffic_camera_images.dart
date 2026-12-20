import 'dart:async';

import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/camera_image_source.dart';
import 'package:flutter/foundation.dart';

/// Why a camera shows no picture.
enum CameraImageProblem {
  /// TfL's placeholder: the operator has turned the camera away.
  turnedAway,

  /// It could not be had, or it is too old to show.
  unavailable,
}

/// One still from a camera: the JPEG, when it was taken by the server's
/// clock ([capturedAt], its `Last-Modified`), the server's clock when it
/// answered ([serverTime], its `Date`), and when the answer arrived on the
/// app's monotonic clock ([receivedAt]). Either server time may be missing
/// from a broken answer, and then the age is unknown.
@immutable
class CameraImage {
  const CameraImage({
    required this.bytes,
    required this.capturedAt,
    required this.serverTime,
    required this.receivedAt,
  });

  final Uint8List bytes;
  final DateTime? capturedAt;
  final DateTime? serverTime;
  final DateTime receivedAt;

  /// How old the still is now by the server's clock: its age when it
  /// arrived, plus the time since on [clock]. Never the device's own
  /// clock, which may be wrong. Null when the answer did not say.
  Duration? age(MonotonicClock clock) {
    final captured = capturedAt;
    final server = serverTime;
    if (captured == null || server == null) return null;
    final age =
        server.difference(captured) + clock.now().difference(receivedAt);
    return age.isNegative ? Duration.zero : age;
  }
}

/// A camera's picture as the app knows it, kept up to date while watched:
/// the last [image] (null with a [problem] or before the first answer),
/// why there is none ([problem]), and whether an ask is under way
/// ([loading]). Listeners are told of every change. [close] when done.
class CameraImageFeed extends ChangeNotifier {
  CameraImageFeed._(this.cameraId, this._owner);

  final String cameraId;
  final TrafficCameraImages _owner;

  CameraImage? _image;
  CameraImageProblem? _problem;
  bool _loading = false;
  bool _heldOff = false;
  int _watchers = 1;
  Timer? _next;
  bool _closed = false;

  CameraImage? get image => _image;
  CameraImageProblem? get problem => _problem;
  bool get loading => _loading;

  /// Whether the server asked for cameras to be left alone for a while,
  /// so it is waiting to ask: not a failure of this camera, which is asked
  /// for again once the wait is over.
  bool get heldOff => _heldOff;

  /// Asks again now, as the rider's Try again does, unless the server
  /// asked to be left alone for a while; then once that is over.
  void retry() => _owner._ask(this);

  /// Stops watching. The last answer is kept for a while for the next
  /// watcher.
  void close() => _owner._close(this);

  void _set({CameraImage? image, CameraImageProblem? problem}) {
    _image = image;
    _problem = problem;
    if (!_closed) notifyListeners();
  }

  void _setLoading(bool loading) {
    if (_loading == loading) return;
    _loading = loading;
    if (loading) _heldOff = false;
    if (!_closed) notifyListeners();
  }

  void _setHeldOff() {
    if (_heldOff) return;
    _heldOff = true;
    if (!_closed) notifyListeners();
  }
}

/// The stills of TfL's traffic cameras from the server's `/cams/<id>.jpg`,
/// at the same address as the API.
///
/// A camera watched ([watch]) is asked for at once, unless its last
/// answer is under [refreshEvery] old, then every [refreshEvery] while
/// anything watches it. Watchers of one camera share one feed. The last
/// answers of the [kept] cameras most recently watched are kept, so a
/// sheet opened again shows its picture at once.
///
/// A 404 marked `X-Camera-State: placeholder` is TfL's placeholder, the
/// camera turned away ([CameraImageProblem.turnedAway]); any other refusal,
/// or no answer, keeps the still held if there is one and otherwise is
/// [CameraImageProblem.unavailable]. A 429 holds off every camera for its
/// `Retry-After` (at most [maxHoldOff]) and keeps what is held, the
/// cameras waiting ([CameraImageFeed.heldOff]) rather than failing. An ask
/// that takes over [fetchTimeout] has failed.
///
/// The stills' ages count on [clock], the arrivals' monotonic clock, from
/// the server's own times, and [seconds] ticks for them.
///
/// Named for TfL's cameras, not flutter_map's `MapCamera`.
class TrafficCameraImages {
  TrafficCameraImages({
    CameraImageSource? source,
    ApiService? api,
    ArrivalsService? arrivals,
  }) : _source = source ?? HttpCameraImageSource(),
       _base = Uri.parse((api ?? locator<ApiService>()).client.host),
       _arrivals = arrivals ?? locator<ArrivalsService>();

  final CameraImageSource _source;
  final Uri _base;
  final ArrivalsService _arrivals;

  /// How often a watched camera is asked for again.
  static const refreshEvery = Duration(seconds: 60);

  /// How many cameras' last answers are kept.
  static const kept = 20;

  /// How long a 429 holds off without a `Retry-After`, and at most.
  static const defaultHoldOff = Duration(seconds: 30);
  static const maxHoldOff = Duration(minutes: 2);

  /// How long an ask may take before it counts as failed, so a stalled
  /// one does not hold up Try again and the refresh for ever.
  static const fetchTimeout = Duration(seconds: 15);

  /// The monotonic clock the stills' [CameraImage.receivedAt] are on.
  MonotonicClock get clock => _arrivals.clock;

  /// Ticks once a second, for the stills' ages.
  Listenable get seconds => _arrivals.seconds;

  final _feeds = <String, CameraImageFeed>{};

  /// The last answers, least recently watched first.
  final _kept =
      <
        String,
        ({CameraImage? image, CameraImageProblem? problem, DateTime at})
      >{};

  /// Until when, on [clock], nothing is asked for.
  DateTime? _holdUntil;

  /// The still of [cameraId] on the server.
  Uri imageUrl(String cameraId) => _base.resolve('cams/$cameraId.jpg');

  /// Watches [cameraId]'s still until [CameraImageFeed.close].
  CameraImageFeed watch(String cameraId) {
    final held = _feeds[cameraId];
    if (held != null) {
      held._watchers++;
      return held;
    }
    final feed = _feeds[cameraId] = CameraImageFeed._(cameraId, this);
    final last = _kept.remove(cameraId);
    if (last != null) {
      _kept[cameraId] = last;
      feed
        .._image = last.image
        .._problem = last.problem;
      final since = clock.now().difference(last.at);
      if (since < refreshEvery) {
        _schedule(feed, refreshEvery - since);
        return feed;
      }
    }
    _ask(feed);
    return feed;
  }

  void _close(CameraImageFeed feed) {
    if (feed._closed || --feed._watchers > 0) return;
    feed._closed = true;
    feed._next?.cancel();
    feed._next = null;
    if (identical(_feeds[feed.cameraId], feed)) _feeds.remove(feed.cameraId);
    feed.dispose();
  }

  void _schedule(CameraImageFeed feed, Duration after) {
    feed._next?.cancel();
    feed._next = Timer(after, () {
      feed._next = null;
      _ask(feed);
    });
  }

  /// Asks for [feed]'s still now, or once a hold-off is over.
  void _ask(CameraImageFeed feed) {
    if (feed._closed || feed._loading) return;
    final until = _holdUntil;
    if (until != null) {
      final left = until.difference(clock.now());
      if (left > Duration.zero) {
        feed._setHeldOff();
        _schedule(feed, left);
        return;
      }
      _holdUntil = null;
    }
    feed._next?.cancel();
    feed._next = null;
    unawaited(_fetch(feed));
  }

  Future<void> _fetch(CameraImageFeed feed) async {
    feed._setLoading(true);
    CameraHttpAnswer? answer;
    try {
      answer = await _source.get(imageUrl(feed.cameraId)).timeout(fetchTimeout);
    } on Object catch (error) {
      debugPrint('Cameras: ${feed.cameraId} failed to load: $error');
    }
    final at = clock.now();
    feed._loading = false;
    var next = refreshEvery;
    switch (answer) {
      case CameraHttpAnswer(status: 200, :final bytes, :final headers)
          when bytes.isNotEmpty:
        _settle(
          feed,
          image: CameraImage(
            bytes: bytes,
            capturedAt: parseHttpDate(headers['last-modified']),
            serverTime: parseHttpDate(headers['date']),
            receivedAt: at,
          ),
          at: at,
        );
      case CameraHttpAnswer(status: 404, :final headers)
          when headers['x-camera-state']?.trim().toLowerCase() == 'placeholder':
        _settle(feed, problem: CameraImageProblem.turnedAway, at: at);
      case CameraHttpAnswer(status: 429, :final headers):
        final seconds = int.tryParse(headers['retry-after']?.trim() ?? '');
        var wait = seconds == null
            ? defaultHoldOff
            : Duration(seconds: seconds);
        if (wait > maxHoldOff) wait = maxHoldOff;
        if (wait.isNegative) wait = Duration.zero;
        _holdUntil = at.add(wait);
        next = wait;
        // Not this camera's failure: what is held stays, and it is asked
        // for again once the wait is over.
        feed
          .._heldOff = true
          .._set(image: feed._image, problem: feed._problem);
      default:
        _keepOrFail(feed, at);
    }
    if (!feed._closed) _schedule(feed, next);
  }

  /// A failed ask: the still held stays, else the camera is unavailable.
  void _keepOrFail(CameraImageFeed feed, DateTime at) {
    final image = feed._image;
    if (image != null) {
      feed._set(image: image);
      return;
    }
    _settle(feed, problem: CameraImageProblem.unavailable, at: at);
  }

  void _settle(
    CameraImageFeed feed, {
    CameraImage? image,
    CameraImageProblem? problem,
    required DateTime at,
  }) {
    _kept.remove(feed.cameraId);
    while (_kept.length >= kept) {
      _kept.remove(_kept.keys.first);
    }
    _kept[feed.cameraId] = (image: image, problem: problem, at: at);
    feed._set(image: image, problem: problem);
  }
}
