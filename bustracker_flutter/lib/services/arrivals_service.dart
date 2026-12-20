import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/foreground_poller.dart';
import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/widgets.dart';

/// Arrival predictions joined to live GPS, from the server's arrivals
/// endpoint: a stop's arrivals ([watchStop]), a changing set of stops' in
/// one call ([watchStopSet]) and one bus's journey ([watchBus]).
///
/// What a sheet watches is asked for at once, then again [pollInterval]
/// after each answer, while anything watches it and the app is in the
/// foreground ([ForegroundPoller]). Watchers of the same stop or bus share
/// one feed. A failed request keeps the last answer and is tried again at
/// the next poll. A [StopsFeed] keeps its own cadence instead.
///
/// Each answer comes with its [AnswerTime], for a freshness label to count
/// on from, rechecking on the one [seconds] ticker every label shares.
/// Every call goes through [ApiService.request], so the server's limits
/// hold it off: a poll while held off fails without asking, and the next
/// poll tries again.
class ArrivalsService {
  ArrivalsService({ApiService? api, MonotonicClock? clock, math.Random? random})
    : _api = api ?? locator<ApiService>(),
      clock = clock ?? MonotonicClock(),
      _random = random ?? math.Random();

  final ApiService _api;

  /// Spreads a [StopsFeed]'s polls.
  final math.Random _random;

  Client get _client => _api.client;

  /// The device's monotonic clock, which every [AnswerTime] is on.
  final MonotonicClock clock;

  /// Ticks once a second for the freshness labels.
  final seconds = SecondTicker();

  /// How long after each answer the next is asked for.
  static const pollInterval = Duration(seconds: 30);

  final _feeds = <String, ArrivalsFeed<Object>>{};

  /// The arrivals at [naptanId], until [ArrivalsFeed.close].
  ArrivalsFeed<StopArrivals> watchStop(String naptanId) => _watch(
    'stop:$naptanId',
    () => _client.arrivals.atStop(naptanId),
    (answer) => answer.serverTime,
  );

  /// The most stops a [StopsFeed] watches, the server's limit for one
  /// call.
  static const maxBatch = 12;

  /// How long a [StopsFeed] asks nothing of a server that answered it has
  /// no `nearbyArrivals`, an older one, before trying it again. Its polls
  /// fail meanwhile without a request.
  static const missingBatchBackoff = Duration(minutes: 5);

  /// The shortest and longest a [StopsFeed] waits between polls, whatever
  /// the server asks for.
  static const minNearbyInterval = Duration(seconds: 30);
  static const maxNearbyInterval = Duration(seconds: 120);

  /// How far either way of the interval a [StopsFeed]'s next poll may
  /// fall, so clients that started together do not stay together.
  static const nearbyJitter = 0.1;

  /// Until when, on [clock], `nearbyArrivals` is not tried.
  DateTime? _batchMissingUntil;

  final _stopsFeeds = <StopsFeed>{};

  /// For the [_stopsFeeds], while there are any.
  ForegroundWatcher? _lifecycle;

  /// A feed of the arrivals at a set of stops that can change while it
  /// runs ([StopsFeed.stops]), polled only while [StopsFeed.active], until
  /// [StopsFeed.close].
  StopsFeed watchStopSet() {
    _lifecycle ??= ForegroundWatcher(
      onHide: _syncStopsFeeds,
      onShow: _syncStopsFeeds,
    );
    final feed = StopsFeed._(this);
    _stopsFeeds.add(feed);
    return feed;
  }

  /// The stops' arrivals in one call (`nearbyArrivals`), with how long the
  /// server would like the app to wait before asking again, unless the
  /// server said it has no such call less than [missingBatchBackoff] ago.
  /// Serverpod answers a method it does not have as a bad request (an
  /// endpoint as not found).
  Future<({List<StopArrivals?> stops, int? refreshSeconds})> _batch(
    List<String> ids,
  ) async {
    final until = _batchMissingUntil;
    if (until != null && clock.now().isBefore(until)) {
      throw const BatchUnavailableException();
    }
    try {
      final answer = await _client.arrivals.nearbyArrivals(ids);
      return (stops: answer.stops, refreshSeconds: answer.refreshSeconds);
    } on Object catch (error) {
      if (_isMissing(error)) {
        _batchMissingUntil = clock.now().add(missingBatchBackoff);
      }
      rethrow;
    }
  }

  static bool _isMissing(Object error) =>
      error is ServerpodClientBadRequest || error is ServerpodClientNotFound;

  /// The wait the server asked for, held to [minNearbyInterval] ..
  /// [maxNearbyInterval]; [minNearbyInterval] when it did not say.
  static Duration nearbyInterval(int? refreshSeconds) {
    final asked = Duration(
      seconds: refreshSeconds ?? minNearbyInterval.inSeconds,
    );
    if (asked < minNearbyInterval) return minNearbyInterval;
    if (asked > maxNearbyInterval) return maxNearbyInterval;
    return asked;
  }

  /// Where the bus [plate] is and the stops ahead of it, until
  /// [ArrivalsFeed.close].
  ArrivalsFeed<BusJourney> watchBus(String plate) => _watch(
    'bus:$plate',
    () => _client.arrivals.forBus(plate),
    (answer) => answer.serverTime,
  );

  ArrivalsFeed<T> _watch<T extends Object>(
    String key,
    Future<T> Function() fetch,
    DateTime Function(T) serverTimeOf,
  ) {
    final held = _feeds[key];
    if (held != null) {
      held._watchers++;
      return held as ArrivalsFeed<T>;
    }
    return _feeds[key] = ArrivalsFeed<T>._(
      this,
      key,
      () => _api.request(fetch),
      serverTimeOf,
    );
  }

  void _stopsClosed(StopsFeed feed) {
    _stopsFeeds.remove(feed);
    if (_stopsFeeds.isNotEmpty) return;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  void _syncStopsFeeds() {
    for (final feed in _stopsFeeds.toList()) {
      feed._sync();
    }
  }
}

/// A stop's latest arrivals and the time on their answer.
typedef StopTimes = ({StopArrivals arrivals, AnswerTime answeredAt});

/// The arrivals at a set of stops, such as a list on screen, asked for in
/// one call for them all ([ArrivalsService.maxBatch] at most) every
/// [interval] after the last such answer, while [active] and the app is in
/// the foreground. The [interval] is the server's: the `refreshSeconds` of
/// its latest answer, held to 30 … 120 s ([ArrivalsService.nearbyInterval]),
/// and each poll falls within ±10 % of it, at random, so clients do not
/// keep in step.
///
/// The set can change without upsetting that cadence: a stop that joins
/// is asked for at once on its own call, with any others not asked for
/// within the interval, and a stop that leaves is forgotten. An unchanged
/// set is asked for no more than once an interval, however often it is
/// set again or in whatever order. Made [active] again, the next call
/// waits out what is left of the interval since the last answer.
///
/// Each stop keeps its last answer until a later one replaces it; one the
/// server could not answer for is forgotten. A failed call keeps what is
/// held. Listeners are told of every answer and failure.
class StopsFeed extends ChangeNotifier {
  StopsFeed._(this._service);

  final ArrivalsService _service;

  Set<String> _ids = const {};
  bool _active = false;
  bool _closed = false;
  final _answers = <String, StopTimes>{};

  /// When each stop was last asked for, on [ArrivalsService.clock].
  final _askedAt = <String, DateTime>{};

  /// When the last call for the whole set came back.
  DateTime? _polledAt;

  Duration _interval = ArrivalsService.minNearbyInterval;

  /// How long after an answer the server would like the next: the latest
  /// answer's, 30 s until one says.
  Duration get interval => _interval;
  Timer? _next;

  /// Whether a call for the whole set is on its way.
  bool _polling = false;
  Object? _error;

  /// The latest arrivals at [naptanId], or null while none are held.
  StopTimes? timesAt(String naptanId) => _answers[naptanId];

  /// Why the latest call failed, or null when it succeeded.
  Object? get error => _error;

  /// The stops watched: the first [ArrivalsService.maxBatch] of those
  /// given, in no particular order.
  Set<String> get stops => _ids;
  set stops(Iterable<String> naptanIds) {
    if (_closed) return;
    final ids = naptanIds.take(ArrivalsService.maxBatch).toSet();
    if (setEquals(ids, _ids)) return;
    _ids = ids;
    _askedAt.removeWhere((id, _) => !ids.contains(id));
    final before = _answers.length;
    _answers.removeWhere((id, _) => !ids.contains(id));
    _sync();
    if (_answers.length != before) notifyListeners();
  }

  /// Whether the stops are on screen, so worth asking for.
  bool get active => _active;
  set active(bool value) {
    if (_closed || value == _active) return;
    _active = value;
    _sync();
  }

  bool get _running =>
      !_closed &&
      _active &&
      (_service._lifecycle?.isForeground ?? false) &&
      _ids.isNotEmpty;

  /// Starts, keeps or stops the polling to match [_running].
  void _sync() {
    if (!_running) {
      _next?.cancel();
      _next = null;
      return;
    }
    if (_next == null && !_polling) {
      final polledAt = _polledAt;
      final since = polledAt == null
          ? null
          : _service.clock.now().difference(polledAt);
      if (since == null || since >= _interval) {
        unawaited(_poll());
        return;
      }
      _next = Timer(_interval - since, _poll);
    }
    _askMissing();
  }

  /// Asks for the whole set, then again about [interval] after the answer
  /// while running.
  Future<void> _poll() async {
    _next?.cancel();
    _next = null;
    _polling = true;
    await _ask(_ids.toList()..sort());
    _polling = false;
    if (_closed) return;
    _polledAt = _service.clock.now();
    if (_running) {
      final spread =
          1 +
          ArrivalsService.nearbyJitter *
              (2 * _service._random.nextDouble() - 1);
      // Held to the bounds after the spread, so never below 30 s.
      var wait = _interval * spread;
      if (wait < ArrivalsService.minNearbyInterval) {
        wait = ArrivalsService.minNearbyInterval;
      } else if (wait > ArrivalsService.maxNearbyInterval) {
        wait = ArrivalsService.maxNearbyInterval;
      }
      _next = Timer(wait, _poll);
    }
  }

  /// Asks at once for the stops not asked for within the interval, as
  /// those that just joined.
  void _askMissing() {
    final now = _service.clock.now();
    bool asked(String id) {
      final at = _askedAt[id];
      return at != null && now.difference(at) < _interval;
    }

    final missing = [
      for (final id in _ids)
        if (!asked(id)) id,
    ]..sort();
    if (missing.isNotEmpty) unawaited(_ask(missing));
  }

  Future<void> _ask(List<String> ids) async {
    final askedAt = _service.clock.now();
    for (final id in ids) {
      _askedAt[id] = askedAt;
    }
    try {
      final batch = await _service._api.request(() => _service._batch(ids));
      if (_closed) return;
      final answers = batch.stops;
      _interval = ArrivalsService.nearbyInterval(batch.refreshSeconds);
      for (final (i, id) in ids.indexed) {
        if (!_ids.contains(id)) continue;
        final answer = i < answers.length ? answers[i] : null;
        if (answer == null) {
          _answers.remove(id);
        } else {
          _answers[id] = (
            arrivals: answer,
            answeredAt: AnswerTime(answer.serverTime, _service.clock),
          );
        }
      }
      _error = null;
    } on Object catch (error) {
      if (_closed) return;
      _error = error;
    }
    notifyListeners();
  }

  /// Stops the polling for good.
  void close() {
    if (_closed) return;
    _closed = true;
    _next?.cancel();
    _next = null;
    _service._stopsClosed(this);
    dispose();
  }
}

/// One stop's arrivals or one bus's journey, kept current while watched.
/// Listeners are told of every answer and failure.
class ArrivalsFeed<T extends Object> extends ChangeNotifier {
  ArrivalsFeed._(
    this._service,
    this._key,
    Future<T> Function() fetch,
    this._serverTimeOf,
  ) {
    _poller = ForegroundPoller(
      ask: fetch,
      interval: ArrivalsService.pollInterval,
      onAnswer: _onAnswer,
      onError: _onError,
    )..start();
  }

  final ArrivalsService _service;
  final String _key;
  final DateTime Function(T) _serverTimeOf;
  late final ForegroundPoller<T> _poller;

  int _watchers = 1;
  T? _value;
  AnswerTime? _answeredAt;
  Object? _error;
  bool _closed = false;

  /// The latest answer, or null before the first.
  T? get value => _value;

  /// The time on [value], or null before the first.
  AnswerTime? get answeredAt => _answeredAt;

  /// Why the latest request failed, or null when it succeeded.
  Object? get error => _error;

  /// Stops this watcher's interest; the last to close stops the polling.
  void close() {
    if (_closed || --_watchers > 0) return;
    _closed = true;
    _poller.close();
    _service._feeds.remove(_key);
    dispose();
  }

  /// Asks for the latest now, as a poll does, the next poll then following
  /// [ArrivalsService.pollInterval] after the answer. A request already on
  /// its way serves instead. Nothing in the background or once closed.
  void refresh() {
    if (!_poller.isAsking) _poller.refresh();
  }

  void _onAnswer(T value) {
    _value = value;
    _answeredAt = AnswerTime(_serverTimeOf(value), _service.clock);
    _error = null;
    notifyListeners();
  }

  void _onError(Object error) {
    _error = error;
    notifyListeners();
  }
}

/// Tells its listeners once a second, while it has any and the app is in
/// the foreground: one timer for every label that counts the seconds. On
/// coming back to the foreground it tells them at once.
class SecondTicker extends ChangeNotifier {
  Timer? _timer;
  ForegroundWatcher? _lifecycle;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _sync();
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _sync();
  }

  void _sync() {
    if (hasListeners) {
      _lifecycle ??= ForegroundWatcher(onHide: _sync, onShow: _onShow);
    } else {
      _lifecycle?.dispose();
      _lifecycle = null;
    }
    final run = _lifecycle?.isForeground ?? false;
    if (run && _timer == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        notifyListeners();
      });
    } else if (!run && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  void _onShow() {
    _sync();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }
}

/// Why [ArrivalsService.watchStopSet] asked nothing: the server lately said
/// it has no batched call.
class BatchUnavailableException implements Exception {
  const BatchUnavailableException();

  @override
  String toString() => 'BatchUnavailableException';
}
