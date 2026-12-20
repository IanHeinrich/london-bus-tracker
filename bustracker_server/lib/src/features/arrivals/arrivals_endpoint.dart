import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/nearby_pace.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/live/live_frame.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/network/ids.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'arrival_join.dart';
import 'arrivals_cache.dart';

/// Arrival predictions joined to live positions.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Predictions are fetched only when asked for,
/// shared for 30 s ([ArrivalsCache]) and within the process's [TflBudget].
/// Each call counts as someone watching, so the live feed stays polled and
/// the buses can be joined.
///
/// TfL is asked only about stops the network index holds, and plates the
/// live feed currently reports or a held stop answer names; anything else
/// gets an empty answer, so a bad id costs neither a request nor a cache
/// entry. A call for one stop or one bus that has to reach TfL also counts
/// against the client's [Limits.tflFetches].
class ArrivalsEndpoint extends Endpoint {
  /// The buses predicted at the stop [naptanId] (e.g. `490000007F`), soonest
  /// first, each with an arrival range and its live position when there is
  /// one. A stop the network does not hold has none.
  ///
  /// Throws [ArrivalsUnavailableException] when predictions cannot be
  /// fetched and none under two minutes old are held.
  Future<StopArrivals> atStop(Session session, String naptanId) async {
    ClientLimits.shared.admit(session);
    final live = LivePipeline.shared;
    live.demand.touch();
    final network = await NetworkIndex.shared.current(session);
    final id = _stopKey(network, naptanId);
    final cached = await _predictions(
      session,
      network,
      id,
      TflDemand.rider,
      mayFetch: () {
        ClientLimits.shared.admitTflFetch(session);
        return true;
      },
    );
    if (cached == null) return _noArrivals(live.clock(), id);
    return _join(live, network).atStop(id, cached);
  }

  /// The most stops [nearbyArrivals] answers in one call.
  static const int maxBatch = 12;

  /// The buses predicted at each of the Nearby stops [naptanIds], as
  /// [atStop] answers them, one entry per id in the order asked so the
  /// answers zip with the ids, and how many seconds the app should wait
  /// before asking again ([NearbyPace]): 30 while TfL demand is low, up to
  /// 120 when Nearby refreshes from everyone would outrun the TfL budget.
  /// A stop asked for twice is fetched once.
  ///
  /// TfL answers one stop per request (`StopPoint/{id}/Arrivals` takes no
  /// list of ids), so the stops not held fresh are fetched each on its own,
  /// together, through the shared cache, as [TflDemand.batch]: they give way
  /// to [atStop] and [forBus] when the TfL budget runs low.
  ///
  /// An entry is null when that stop's predictions cannot be fetched and
  /// none under two minutes old are held; the other stops are answered
  /// regardless.
  ///
  /// A held answer younger than half that interval, and at least 30 s, is
  /// served without asking TfL, so what the app shows is never much older
  /// than it would be at the fastest pace; [atStop] and [forBus] still
  /// treat answers over 30 s as stale.
  ///
  /// Counts against the client's [Limits.atStops] as well, and each stop
  /// that has to reach TfL against its [Limits.tflBatchFetches]; a stop
  /// over that is answered from what is held, or null. Throws
  /// [InvalidBoundsException] for more than [maxBatch] ids, without
  /// counting the call.
  Future<NearbyArrivals> nearbyArrivals(
    Session session,
    List<String> naptanIds,
  ) async {
    if (naptanIds.length > maxBatch) {
      throw InvalidBoundsException(
        message: 'At most $maxBatch stops may be asked for at once.',
      );
    }
    final interval = NearbyPace.shared.interval;
    final stops = await _batch(session, naptanIds, _batchFreshFor(interval));
    return NearbyArrivals(stops: stops, refreshSeconds: interval.inSeconds);
  }

  /// How long a held answer counts as fresh for a batch at [interval].
  static Duration _batchFreshFor(Duration interval) {
    final half = interval ~/ 2;
    return half > ArrivalsCache.ttl ? half : ArrivalsCache.ttl;
  }

  /// The stops of [nearbyArrivals], counting answers under [freshFor] as
  /// fresh.
  Future<List<StopArrivals?>> _batch(
    Session session,
    List<String> naptanIds,
    Duration freshFor,
  ) async {
    ClientLimits.shared.admit(session, Limits.atStops);
    final live = LivePipeline.shared;
    live.demand.touch();
    final network = await NetworkIndex.shared.current(session);
    final ids = [for (final id in naptanIds) _stopKey(network, id)];
    final unique = ids.toSet().toList();
    final held = await Future.wait([
      for (final id in unique)
        _predictionsOrUnavailable(
          session,
          network,
          id,
          freshFor: freshFor,
          mayFetch: () => ClientLimits.shared.tryTflBatchFetch(session),
        ),
    ]);
    // One frame for the whole batch rather than one per stop, built once
    // every answer is in so it is as current as they are.
    final join = _join(live, network);
    final byId = {
      for (var i = 0; i < unique.length; i++)
        unique[i]: switch (held[i]) {
          (unavailable: true, cached: _) => null,
          (unavailable: false, cached: null) => _noArrivals(
            join.now,
            unique[i],
          ),
          (unavailable: false, cached: final cached?) => join.atStop(
            unique[i],
            cached,
          ),
        },
    };
    return [for (final id in ids) byId[id]];
  }

  /// Where the bus with [plate] (e.g. `LTZ1521`, spaces ignored) is, and
  /// the stops ahead on its current trip with arrival ranges. A plate that
  /// neither the live feed currently reports nor any held stop answer
  /// predicts (a bus with no GPS fix is still predicted at stops), or an id
  /// not shaped like one, has no vehicle and no calls, and TfL is not
  /// asked.
  ///
  /// Throws [ArrivalsUnavailableException] as [atStop] does.
  Future<BusJourney> forBus(Session session, String plate) async {
    ClientLimits.shared.admit(session);
    final live = LivePipeline.shared;
    live.demand.touch();
    final id = plate.replaceAll(_whitespace, '').toUpperCase();
    final frame = _plate.hasMatch(id) ? _currentFrame(live) : null;
    if (frame == null ||
        (frame[id] == null && !ArrivalsCache.shared.predictsAtAnyStop(id))) {
      final now = live.clock();
      return BusJourney(serverTime: now, predictionsAt: now, calls: []);
    }
    final network = await NetworkIndex.shared.current(session);
    final cached = await ArrivalsCache.shared.forVehicle(
      session,
      id,
      mayFetch: () {
        ClientLimits.shared.admitTflFetch(session);
        return true;
      },
    );
    return ArrivalJoin(
      frame: frame,
      network: network,
      now: live.clock(),
    ).forBus(id, cached);
  }

  /// The predictions for the stop keyed [id] ([_stopKey]), fetched if need be as
  /// [demand], if [mayFetch] allows it; null, with no request, for a stop
  /// the network does not hold.
  Future<CachedPredictions?> _predictions(
    Session session,
    NetworkSnapshot network,
    String id,
    TflDemand demand, {
    Duration? freshFor,
    bool Function()? mayFetch,
  }) async {
    if (network.stop(id) == null) return null;
    return ArrivalsCache.shared.atStop(
      session,
      id,
      demand: demand,
      freshFor: freshFor,
      mayFetch: mayFetch,
    );
  }

  /// As [_predictions] for a batch, marking a stop whose arrivals are
  /// unavailable rather than throwing.
  Future<({bool unavailable, CachedPredictions? cached})>
  _predictionsOrUnavailable(
    Session session,
    NetworkSnapshot network,
    String id, {
    required Duration freshFor,
    required bool Function() mayFetch,
  }) async {
    try {
      final cached = await _predictions(
        session,
        network,
        id,
        TflDemand.batch,
        freshFor: freshFor,
        mayFetch: mayFetch,
      );
      return (unavailable: false, cached: cached);
    } on ArrivalsUnavailableException {
      return (unavailable: true, cached: null);
    }
  }

  ArrivalJoin _join(LivePipeline live, NetworkSnapshot network) => ArrivalJoin(
    frame: _currentFrame(live),
    network: network,
    now: live.clock(),
  );
}

/// [naptanId] as the stop's id is stored, matched ignoring case, so TfL is
/// asked with the id as it gave it; normalised, as the answer names it, for
/// a stop the network does not hold.
String _stopKey(NetworkSnapshot network, String naptanId) =>
    network.stopIgnoringCase(naptanId.trim())?.naptanId ??
    normaliseStopId(naptanId);

/// The live frame within [_frameMaxAge] of now, not as of the last tick: an
/// answer should place each bus where it was last seen.
LiveFrame _currentFrame(LivePipeline live) => live.frame(maxAge: _frameMaxAge);

/// How old a frame an answer may be joined to. Building one visits every
/// live bus, so a frame per call would let many cheap calls cost a lot;
/// a bus reports about every 45 s, so a second's reuse loses nothing.
const Duration _frameMaxAge = Duration(seconds: 1);

/// The answer for a stop the network does not hold.
StopArrivals _noArrivals(DateTime now, String naptanId) => StopArrivals(
  serverTime: now,
  naptanId: naptanId,
  predictionsAt: now,
  arrivals: [],
);

final RegExp _whitespace = RegExp(r'\s');

/// A UK registration as TfL and BODS give it: letters and digits only, at
/// most eight (current plates have seven).
final RegExp _plate = RegExp(r'^[A-Z0-9]{2,8}$');
