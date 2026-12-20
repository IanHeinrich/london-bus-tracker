import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_lab/src/load/load_metrics.dart';
import 'package:bustracker_lab/src/load/load_plan.dart';
import 'package:bustracker_lab/src/load/load_transport.dart';

/// The address the [index]th simulated client calls from: 10.x.y.z.
///
/// index + 1 is spread over the address's low 24 bits, a byte each, so
/// every client up to 16,777,215 has its own address and none is
/// 10.0.0.0.
String loadClientIp(int index) {
  final n = index + 1;
  return '10.${(n >> 16) & 255}.${(n >> 8) & 255}.${n & 255}';
}

const _searches = [
  'Oxford Circus',
  '73',
  'Victoria',
  'Westminster',
  'Piccadilly',
  '453',
  'Trafalgar Square',
  'Marble Arch',
];

/// One simulated app client: a live stream over its map, and the calls a
/// rider's app makes beside it. What it sees is counted in [metrics].
class SimClient {
  SimClient({
    required this.ip,
    required this.transport,
    required this.plan,
    required this.random,
  });

  final String ip;
  final LoadTransport transport;
  final LoadPlan plan;
  final math.Random random;

  /// The metrics of the step now running.
  late LoadMetrics metrics;

  /// Whether its stream has sent a snapshot and is still up.
  bool streaming = false;
  bool _stopped = false;
  StreamController<LiveSubscription>? _subscriptions;
  StreamSubscription<LiveUpdate>? _updates;
  final List<Timer> _timers = [];
  List<String> _stops = const [];

  late final double _lat =
      plan.area.minLat +
      random.nextDouble() * (plan.area.maxLat - plan.area.minLat);
  late final double _lon =
      plan.area.minLon +
      random.nextDouble() * (plan.area.maxLon - plan.area.minLon);

  void start() {
    _openStream();
    unawaited(_loadStops());
    _every(plan.pollEvery, _poll);
    _after(plan.pollEvery * random.nextDouble(), _pollNearby);
    _every(plan.searchEvery, _search);
  }

  /// Runs [action] once after [wait], unless the client has stopped.
  void _after(Duration wait, Future<void> Function() action) {
    late final Timer timer;
    timer = Timer(wait, () {
      // Fired: drop it, so a long run of polls does not pile up.
      _timers.remove(timer);
      if (!_stopped) unawaited(action());
    });
    _timers.add(timer);
  }

  /// Runs [action] every [period], first after a random part of it, so the
  /// clients do not all ask at once.
  void _every(Duration period, Future<void> Function() action) {
    final first = period * random.nextDouble();
    _timers.add(
      Timer(first, () {
        if (_stopped) return;
        unawaited(action());
        _timers.add(Timer.periodic(period, (_) => unawaited(action())));
      }),
    );
  }

  /// A phone's z15 map: about 1.3 km across and 2.2 km tall.
  LiveSubscription _subscription() => LiveSubscription(
    minLat: _lat - 0.010,
    minLon: _lon - 0.0095,
    maxLat: _lat + 0.010,
    maxLon: _lon + 0.0095,
    zoom: 15,
  );

  void _openStream() {
    if (_stopped) return;
    final opened = Stopwatch()..start();
    var first = true;
    Object? failure;
    final subscriptions = _subscriptions = StreamController<LiveSubscription>();
    subscriptions.add(_subscription());
    _updates = transport
        .subscribe(ip, subscriptions.stream)
        .listen(
          (update) {
            metrics.vehicles += update.vehicles.length;
            if (update.isSnapshot) {
              metrics.snapshots++;
              if (first) {
                first = false;
                streaming = true;
                metrics.streamsOpened++;
                metrics.firstSnapshotMs.add(opened.elapsedMilliseconds);
              }
            } else {
              final now = DateTime.now().toUtc();
              metrics.deltaLatencyMs.add(
                now.difference(update.serverTime).inMilliseconds,
              );
            }
          },
          onError: (Object error) {
            failure = error;
            if (_stopped) return;
            _count(
              first ? metrics.streamFailures : metrics.streamDrops,
              _errorName(error),
            );
          },
          onDone: () {
            streaming = false;
            if (_stopped) return;
            unawaited(subscriptions.close());
            final wait = _retryAfter(failure);
            late final Timer retry;
            retry = Timer(wait, () {
              // Fired: drop it, so a long run of retries does not pile up.
              _timers.remove(retry);
              _openStream();
            });
            _timers.add(retry);
          },
          cancelOnError: false,
        );
  }

  Future<void> _loadStops() async {
    try {
      final nearby = await _call<List<StopSummary>>(
        'network',
        'stopSummaries',
        {
          'minLat': _lat - 0.004,
          'minLon': _lon - 0.006,
          'maxLat': _lat + 0.004,
          'maxLon': _lon + 0.006,
          'limit': 10,
        },
      );
      _stops = [for (final s in nearby) s.stop.naptanId];
      final box = _subscription();
      await _call<StopsInBounds>('network', 'stopsInBounds', {
        'minLat': box.minLat,
        'minLon': box.minLon,
        'maxLat': box.maxLat,
        'maxLon': box.maxLon,
      });
    } on Object {
      // Counted in _call; the client goes on without stops.
    }
  }

  Future<void> _poll() async {
    if (_stopped || _stops.isEmpty) return;
    await _quiet(
      _call<StopArrivals>('arrivals', 'atStop', {'naptanId': _stops.first}),
    );
  }

  /// Asks for the Nearby stops' times, then asks again after the server's
  /// `refreshSeconds`, as the app does; after [LoadPlan.pollEvery] when it
  /// gave none, the call failed or there were no stops yet.
  Future<void> _pollNearby() async {
    var wait = plan.pollEvery;
    if (_stops.isNotEmpty) {
      try {
        final answer = await _call<NearbyArrivals>(
          'arrivals',
          'nearbyArrivals',
          {'naptanIds': _stops},
        );
        if (answer.refreshSeconds > 0) {
          wait = Duration(seconds: answer.refreshSeconds);
        }
      } on Object {
        // Counted in _call.
      }
    }
    _after(wait, _pollNearby);
  }

  Future<void> _search() async {
    if (_stopped) return;
    await _quiet(
      _call<SearchResults>('search', 'search', {
        'query': _searches[random.nextInt(_searches.length)],
        'nearLat': _lat,
        'nearLon': _lon,
      }),
    );
  }

  Future<void> _quiet(Future<Object?> call) async {
    try {
      await call;
    } on Object {
      // Counted in _call.
    }
  }

  Future<T> _call<T>(
    String endpoint,
    String method,
    Map<String, dynamic> args,
  ) async {
    final name = '$endpoint.$method';
    final timer = Stopwatch()..start();
    try {
      final result = await transport.call<T>(ip, endpoint, method, args);
      if (!_stopped) {
        (metrics.callMs[name] ??= []).add(timer.elapsedMilliseconds);
      }
      return result;
    } on Object catch (error) {
      if (!_stopped) {
        _count(metrics.callErrors, '$name: ${_errorName(error)}');
      }
      rethrow;
    }
  }

  Duration _retryAfter(Object? error) {
    final jitter = Duration(milliseconds: random.nextInt(5000));
    if (error is RateLimitedException) {
      return Duration(seconds: error.retryAfterSeconds) + jitter;
    }
    return plan.retryAfter + jitter;
  }

  Future<void> stop() async {
    _stopped = true;
    for (final timer in _timers) {
      timer.cancel();
    }
    await _updates?.cancel();
    // Never listened to when the stream failed to open, so not awaited.
    unawaited(_subscriptions?.close());
  }
}

/// Adds one to [key] in [counts].
void _count(Map<String, int> counts, String key) =>
    counts[key] = (counts[key] ?? 0) + 1;

String _errorName(Object error) => switch (error) {
  OpenMethodStreamException(:final responseType) =>
    'OpenMethodStreamException(${responseType.name})',
  LoadHttpException(:final statusCode) => 'HTTP $statusCode',
  TooManyStreamsException() => 'TooManyStreamsException',
  RateLimitedException() => 'RateLimitedException',
  InvalidBoundsException() => 'InvalidBoundsException',
  TimeoutException() => 'Timeout',
  _ => '${error.runtimeType}',
};
