import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:stacked/stacked.dart';

/// How the live stream is doing, as the map shows it.
enum LiveConnection {
  /// Nothing is being watched, or the app is in the background.
  idle,

  /// The first stream is opening and nothing has arrived on it yet.
  connecting,

  /// A message has arrived on the current stream.
  live,

  /// The stream failed and a new one is due or opening. The buses shown
  /// are as of the last message, not live.
  reconnecting,

  /// The server refused the subscription as invalid; nothing is retried
  /// until the map asks for a different one.
  refused,
}

/// A bus as a message or an answer gave it, and the time on that.
typedef VehicleFix = ({LiveVehicle vehicle, AnswerTime answeredAt});

/// The live buses for one viewport, from the server's stream.
///
/// [watch] says what to watch; the stream runs while something is watched
/// and the app is in the foreground. Every attempt opens a new stream with a
/// new subscription controller, as Serverpod neither reconnects nor
/// resubscribes on its own. A failed stream is retried after
/// [_retryDelay]: 1, 2, 4 … 30 s, longer when the server is busy: at its
/// stream cap ([TooManyStreamsException]) or with this client over its
/// limit ([RateLimitedException], never sooner than the wait it asks for).
/// Each is within ±25 % so clients dropped together do not return
/// together. The delay grows until a stream has carried a delta, the
/// server's sign that it stayed up past its snapshot. A subscription the
/// server refuses ([InvalidBoundsException]) is not retried until it
/// changes.
///
/// A snapshot replaces [vehicles]; a delta upserts by plate and deletes the
/// plates it removes. Deltas come about every 15 s even when empty, so any
/// message counts as a heartbeat. Each message is also passed on, after it
/// is applied, on [updates].
///
/// A stream that goes quiet is failed as a dropped one is, and retried the
/// same way: one that has carried nothing for [silenceLimit], or nothing at
/// all [firstMessageLimit] after it opened, when its snapshot should have
/// come at once. A phone that froze the page can hand back a stream that
/// looks open and carries nothing. A dead socket under it is the client's
/// to find: its pings fail it within 40 s.
class LiveService with ListenableServiceMixin {
  LiveService({Client? client, math.Random? random})
    : _client = client ?? locator<ApiService>().client,
      _random = random ?? math.Random();

  final Client _client;

  /// Spreads the retry delays.
  final math.Random _random;

  /// The longest wait between attempts after ordinary failures.
  static const maxRetryDelay = Duration(seconds: 30);

  /// The first wait, and the longest, when the server is at its stream cap.
  static const busyRetryDelay = Duration(seconds: 15);
  static const maxBusyRetryDelay = Duration(minutes: 2);

  /// How long an open stream may carry nothing before it is failed. The
  /// server sends a delta after each poll of the feed, every 15 s, but a
  /// slow poll can take up to 60 s (twice the feed's 30 s timeout), so a
  /// healthy stream can be quiet for 75 s.
  static const silenceLimit = Duration(seconds: 90);

  /// How long a new stream may wait for its first message, the snapshot
  /// the server sends as it opens, before it is failed.
  static const firstMessageLimit = Duration(seconds: 10);

  final _vehicles = <String, LiveVehicle>{};
  final _updates = StreamController<LiveUpdate>.broadcast(sync: true);

  LiveConnection _connection = LiveConnection.idle;

  /// What the map wants to watch, or null when nothing is watched.
  LiveSubscription? _wanted;

  /// The subscription the server last refused as invalid.
  LiveSubscription? _refused;

  ForegroundWatcher? _lifecycle;
  bool get _foreground => _lifecycle?.isForeground ?? true;
  _Attempt? _attempt;
  Timer? _retry;
  int _failures = 0;

  /// The buses in the current subscription, by plate.
  Map<String, LiveVehicle> get vehicles => UnmodifiableMapView(_vehicles);

  LiveConnection get connection => _connection;

  /// Whether something is being watched: between [watch] and [stop].
  bool get isWatching => _wanted != null;

  /// Every message as it arrives, after [vehicles] has taken it. Delivered
  /// synchronously, so a listener can note when it arrived.
  Stream<LiveUpdate> get updates => _updates.stream;

  /// How long to wait before the attempt after [failures] failures in a
  /// row, the last of which was [error]. [spread], from 0 to 1, places it
  /// between 75 % and 125 % of the nominal delay, and never before the
  /// wait a [RateLimitedException] asks for, up to [maxBusyRetryDelay].
  static Duration _retryDelay(int failures, Object? error, double spread) {
    final busy =
        error is TooManyStreamsException || error is RateLimitedException;
    final doublings = math.min(failures - 1, 16);
    var delay = busy
        ? busyRetryDelay * (1 << doublings)
        : Duration(seconds: 1 << doublings);
    final cap = busy ? maxBusyRetryDelay : maxRetryDelay;
    if (delay > cap) delay = cap;
    delay *= 0.75 + 0.5 * spread;
    if (error is RateLimitedException) {
      var asked = Duration(seconds: error.retryAfterSeconds);
      if (asked > maxBusyRetryDelay) asked = maxBusyRetryDelay;
      if (delay < asked) delay = asked;
    }
    return delay;
  }

  /// Watches [subscription]: opens the stream if it is not open, and
  /// otherwise sends the change on the open one (answered by a snapshot).
  void watch(LiveSubscription subscription) {
    final previous = _wanted;
    if (previous != null && _same(previous, subscription)) return;
    _wanted = subscription;
    _lifecycle ??= ForegroundWatcher(onHide: _onHide, onShow: _onShow);
    if (!_foreground) return;

    final attempt = _attempt;
    if (attempt != null) {
      attempt.send(subscription);
    } else if (_retry == null) {
      _connect();
    }
  }

  /// Stops watching: closes the stream and forgets the buses.
  void stop() {
    _wanted = null;
    _refused = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _disconnect();
    _vehicles.clear();
    _failures = 0;
    _connection = LiveConnection.idle;
    notifyListeners();
  }

  void _onHide() {
    _disconnect();
    _failures = 0;
    _setConnection(LiveConnection.idle);
  }

  void _onShow() {
    if (_wanted != null) _connect();
  }

  void _connect() {
    _retry?.cancel();
    _retry = null;
    final wanted = _wanted;
    if (wanted == null || !_foreground || _attempt != null) return;
    if (_refused != null && _same(_refused!, wanted)) {
      _setConnection(LiveConnection.refused);
      return;
    }
    _refused = null;
    if (_connection != LiveConnection.reconnecting) {
      _setConnection(LiveConnection.connecting);
    }

    final attempt = _Attempt(StreamController<LiveSubscription>());
    _attempt = attempt;
    final Stream<LiveUpdate> updates;
    try {
      updates = _client.live.subscribe(attempt.controller.stream);
    } on Object catch (error) {
      _fail(attempt, error);
      return;
    }
    attempt.send(wanted);
    _watch(attempt, firstMessageLimit);
    attempt.subscription = updates.listen(
      (update) => _onUpdate(attempt, update),
      onError: (Object error) => _fail(attempt, error),
      onDone: () => _fail(attempt, null),
      cancelOnError: true,
    );
  }

  void _onUpdate(_Attempt attempt, LiveUpdate update) {
    if (!identical(attempt, _attempt)) return;
    _watch(attempt, silenceLimit);
    // A snapshot alone does not prove the stream stays up; a delta, about
    // 15 s later, does.
    if (!update.isSnapshot) _failures = 0;
    if (update.isSnapshot) _vehicles.clear();
    for (final plate in update.removed) {
      _vehicles.remove(plate);
    }
    for (final vehicle in update.vehicles) {
      _vehicles[vehicle.plate] = vehicle;
    }
    _connection = LiveConnection.live;
    _updates.add(update);
    notifyListeners();
  }

  void _fail(_Attempt attempt, Object? error) {
    if (!identical(attempt, _attempt)) return;
    _attempt = null;
    attempt.close();
    if (error is InvalidBoundsException) {
      _refused = attempt.sent;
      _setConnection(LiveConnection.refused);
      // Retry at once only if the map has moved on since.
      _connect();
      return;
    }
    _failures++;
    _setConnection(LiveConnection.reconnecting);
    _retry = Timer(
      _retryDelay(_failures, error, _random.nextDouble()),
      _connect,
    );
  }

  /// Fails [attempt] as a dropped stream if nothing arrives on it within
  /// [limit], and closes the client's streaming connection: a silent stream
  /// usually means a dead socket, which the client would otherwise reuse
  /// for the next attempt.
  void _watch(_Attempt attempt, Duration limit) {
    attempt.watchdog?.cancel();
    attempt.watchdog = Timer(limit, () {
      if (!identical(attempt, _attempt)) return;
      _fail(attempt, null);
      unawaited(
        _client.closeStreamingMethodConnections().catchError((Object _) {}),
      );
    });
  }

  /// Ends any stream and pending retry, and closes the client's streaming
  /// connection, so the next stream never starts on a socket that died while
  /// the app was hidden.
  void _disconnect() {
    _retry?.cancel();
    _retry = null;
    final attempt = _attempt;
    _attempt = null;
    if (attempt == null) return;
    attempt.close();
    unawaited(
      _client.closeStreamingMethodConnections().catchError((Object _) {}),
    );
  }

  void _setConnection(LiveConnection connection) {
    if (connection == _connection) return;
    _connection = connection;
    notifyListeners();
  }

  static bool _same(LiveSubscription a, LiveSubscription b) =>
      a.minLat == b.minLat &&
      a.minLon == b.minLon &&
      a.maxLat == b.maxLat &&
      a.maxLon == b.maxLon &&
      a.zoom == b.zoom &&
      a.lineId == b.lineId &&
      listEquals(a.lineIds, b.lineIds) &&
      a.focusedPlate == b.focusedPlate;
}

/// One stream: its own subscription controller, which is never added to
/// once closed.
class _Attempt {
  _Attempt(this.controller);

  final StreamController<LiveSubscription> controller;
  StreamSubscription<LiveUpdate>? subscription;

  /// Fails this stream if nothing arrives on it in time.
  Timer? watchdog;

  /// The latest subscription sent on [controller].
  LiveSubscription? sent;

  void send(LiveSubscription subscription) {
    if (controller.isClosed) return;
    sent = subscription;
    controller.add(subscription);
  }

  void close() {
    watchdog?.cancel();
    watchdog = null;
    unawaited(subscription?.cancel());
    subscription = null;
    if (!controller.isClosed) unawaited(controller.close());
  }
}
