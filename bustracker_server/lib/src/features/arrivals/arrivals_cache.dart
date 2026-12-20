import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/feed_cache.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/feeds/tfl/prediction_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_prediction_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_shared_client.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// One answer from the predictions feed and when it was fetched.
typedef CachedPredictions = Fetched<List<Prediction>>;

/// Arrival predictions per stop and per bus, fetched only when asked for
/// and shared by every caller for [ttl]: a [FeedCache] with a key for
/// each stop and each bus.
///
/// A budget refusal is not remembered, so one for a batch does not hold up
/// a rider who opens the same stop.
///
/// One per process ([shared]); it is in memory only.
class ArrivalsCache {
  ArrivalsCache({
    PredictionSource Function(Session session)? sourceFor,
    DateTime Function()? clock,
    TflBudget? budget,
  }) : _sourceFor = sourceFor ?? _tflSource,
       _cache = FeedCache(
         failureMessage: 'Arrival predictions fetch failed',
         ttl: ttl,
         failureMemory: failureMemory,
         maxStaleAge: maxStaleAge,
         maxEntries: maxEntries,
         clock: clock ?? utcNow,
         budget: budget,
       );

  /// TfL refreshes a prediction about once a minute and edge-caches for
  /// 60 s, so asking more often than this gains nothing.
  static const Duration ttl = Duration(seconds: 30);

  /// How long after a failed fetch no new fetch is tried for that stop or
  /// bus.
  static const Duration failureMemory = Duration(seconds: 10);

  /// The oldest answer served when a fetch fails or is held back. Nearby's
  /// slowest pace (`Limits.nearbyMaxInterval`) is no longer than this.
  static const Duration maxStaleAge = Duration(minutes: 2);

  /// The most answers kept.
  static const int maxEntries = 500;

  /// The process's cache, on TfL and the process's [TflBudget]. Tests
  /// replace it with one on a fake source and clock before calling the
  /// endpoint.
  static ArrivalsCache shared = ArrivalsCache(budget: TflBudget.shared);

  static const String _stopPrefix = 'stop:';

  final PredictionSource Function(Session session) _sourceFor;
  final FeedCache<List<Prediction>> _cache;

  /// The predictions for the stop [naptanId], fetched if need be as
  /// [demand]; [freshFor] and [mayFetch] as for [FeedCache.get].
  ///
  /// Throws [ArrivalsUnavailableException] when they cannot be fetched and
  /// no answer under [maxStaleAge] old is held.
  Future<CachedPredictions> atStop(
    Session session,
    String naptanId, {
    TflDemand demand = TflDemand.rider,
    Duration? freshFor,
    bool Function()? mayFetch,
  }) async => _available(
    await _cache.get(
      session,
      '$_stopPrefix$naptanId',
      () => _sourceFor(session).atStop(naptanId),
      demand: demand,
      freshFor: freshFor,
      mayFetch: mayFetch,
    ),
  );

  /// The predictions for the bus with plate [vehicleId]; [mayFetch] as for
  /// [FeedCache.get].
  ///
  /// Throws [ArrivalsUnavailableException] as [atStop] does.
  Future<CachedPredictions> forVehicle(
    Session session,
    String vehicleId, {
    bool Function()? mayFetch,
  }) async => _available(
    await _cache.get(
      session,
      'vehicle:$vehicleId',
      () => _sourceFor(session).forVehicle(vehicleId),
      demand: TflDemand.rider,
      mayFetch: mayFetch,
    ),
  );

  /// Whether any stop answer held, under [maxStaleAge] old, predicts the
  /// bus with plate [vehicleId]: a plate TfL itself has named.
  bool predictsAtAnyStop(String vehicleId) => _cache.held.any(
    (entry) =>
        entry.$1.startsWith(_stopPrefix) &&
        entry.$2.value.any((p) => p.vehicleId == vehicleId),
  );
}

CachedPredictions _available(CachedPredictions? held) =>
    held ??
    (throw ArrivalsUnavailableException(
      message: 'Arrival predictions are unavailable just now.',
    ));

PredictionSource _tflSource(Session session) =>
    TflPredictionSource(sharedTflClient(session));
