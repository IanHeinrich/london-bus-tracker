import 'package:bustracker_server/src/features/arrivals/arrivals_cache.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/prediction_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../test_tools/serverpod_test_tools.dart';
import 'fake_clock.dart';
import 'fake_prediction_source.dart';
import 'network_seed.dart';
import 'poll_replay.dart';
import 'replay_vehicle_source.dart';
import 'shared_state.dart';

/// Fresh route 73 outbound buses in the replayed polls: [behindPlate] near
/// the Angel, [aheadPlate] further along Essex Road.
const behindPlate = 'LTZ1536';
const aheadPlate = 'LTZ1207';

/// A plate the live feed never reports.
const noGpsPlate = 'XX99ARR';

/// A route 73 outbound stop the network index holds.
const knownStop = '490000235V';

/// A stop no route stores, unique to the arrivals tests.
const unknownStop = 'ARRTEST0000X';

/// The arrivals endpoint over the recorded BODS polls and a TfL that
/// predicts what a test hands it.
class ArrivalsReplay {
  ArrivalsReplay(this._sessionBuilder, this._endpoints);

  final TestSessionBuilder _sessionBuilder;
  final TestEndpoints _endpoints;

  final List<RecordedPoll> polls = route73Polls();

  late FakeClock clock;
  late ReplayVehicleSource bods;
  late FakePredictionSource tfl;
  late LivePoller _poller;

  /// Starts afresh at the first poll with route 73 stored; for `setUp`.
  Future<void> start() async {
    clock = FakeClock(polls.first.fetched);
    resetSharedState(clock: clock);
    bods = ReplayVehicleSource();
    tfl = FakePredictionSource();
    ArrivalsCache.shared = ArrivalsCache(
      sourceFor: (_) => tfl,
      clock: clock.call,
    );
    _poller = replayPoller(bods);
    await seedNetwork(_sessionBuilder.build());
  }

  Future<PollOutcome> pollOnce() => _poller.pollOnce(_sessionBuilder.build());

  /// Plays the first ten polls, keeping demand up through the live endpoint
  /// as a watching app would.
  Future<void> replay() async {
    for (final poll in polls.take(10)) {
      clock.now = poll.fetched;
      await lineBuses();
      bods.current = poll;
      expect(await pollOnce(), PollOutcome.polled);
    }
  }

  /// Route 73's live buses.
  Future<List<LiveVehicle>> lineBuses() async =>
      (await _endpoints.live.lineVehicles(_sessionBuilder, '73')).vehicles;

  Future<LiveVehicle> bus(String plate) async =>
      (await lineBuses()).singleWhere((v) => v.plate == plate);

  Future<RouteStops> route73(RouteDirection direction) async =>
      (await _endpoints.network.routeStops(_sessionBuilder, '73', direction))!;

  /// [count] route 73 outbound stops the network index holds.
  Future<List<String>> knownStops(int count) async => [
    for (final stop in (await route73(
      RouteDirection.outbound,
    )).stops.skip(1).take(count))
      stop.naptanId,
  ];

  Future<StopArrivals> atStop(String naptanId) =>
      _endpoints.arrivals.atStop(_sessionBuilder, naptanId);

  Future<BusJourney> forBus(String plate) =>
      _endpoints.arrivals.forBus(_sessionBuilder, plate);

  Future<List<StopArrivals?>> nearby(List<String> naptanIds) async =>
      (await _endpoints.arrivals.nearbyArrivals(
        _sessionBuilder,
        naptanIds,
      )).stops;

  /// A route 73 prediction made now for [plate] at [naptanId].
  Prediction predict(
    String plate,
    String naptanId,
    Duration inTime, {
    Duration age = Duration.zero,
    String tripId = '391656',
    TravelDirection direction = TravelDirection.outbound,
  }) => prediction(
    plate,
    naptanId,
    now: clock.now,
    inTime: inTime,
    age: age,
    tripId: tripId,
    direction: direction,
  );
}

/// The index in [route] of the first stop more than [margin] metres ahead of
/// [s].
int firstStopAhead(RouteStops route, double s, {double margin = 100}) =>
    route.stopS.indexWhere((stopS) => stopS != null && stopS > s + margin);
