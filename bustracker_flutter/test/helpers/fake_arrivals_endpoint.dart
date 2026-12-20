import 'package:bustracker_client/bustracker_client.dart';

import 'fake_client.dart';

/// The arrivals endpoint, kept simple: a test puts the answer it wants in
/// [stops] or [journeys], and anything else answers empty.
///
/// - `atStop(id)` answers the arrivals in [stops] for that NaPTAN id, with
///   `serverTime` and `predictionsAt` both [FakeClient.now].
/// - `nearbyArrivals(ids)` answers each id as `atStop` would, in order,
///   null for an id in [unavailable], with [refreshSeconds]; more than
///   [maxBatch] ids fail as the server's check does. It throws
///   [batchError] while set.
/// - `forBus(plate)` answers [journeys] for that plate with its
///   `serverTime` replaced by [FakeClient.now]; with none, a journey with
///   no vehicle and no calls.
///
/// All record every request, throw [error] while it is set (e.g. an
/// [ArrivalsUnavailableException] or a [RateLimitedException]).
class FakeArrivalsEndpoint extends EndpointArrivals {
  FakeArrivalsEndpoint(super.caller);

  /// Each stop's arrivals, soonest first, by NaPTAN id.
  final stops = <String, List<StopArrival>>{};

  /// Each bus's journey, by plate.
  final journeys = <String, BusJourney>{};

  /// Thrown by every request while set.
  Object? error;

  /// A copy of `ArrivalsEndpoint.maxBatch`.
  static const maxBatch = 12;

  /// Stops nearbyArrivals answers null for, as when their predictions cannot be
  /// fetched.
  final unavailable = <String>{};

  /// Thrown by nearbyArrivals alone while set.
  Object? batchError;

  /// Every `nearbyArrivals` request's NaPTAN ids, in order.
  final batchRequests = <List<String>>[];

  /// The wait `nearbyArrivals` asks for.
  int refreshSeconds = 30;

  /// Every atStop request's NaPTAN id, in order.
  final stopRequests = <String>[];

  /// Every forBus request's plate, in order.
  final busRequests = <String>[];

  DateTime get _now => (caller as FakeClient).now;

  @override
  Future<StopArrivals> atStop(String naptanId) async {
    stopRequests.add(naptanId);
    final failure = error;
    if (failure != null) throw failure;
    final now = _now;
    return StopArrivals(
      serverTime: now,
      naptanId: naptanId,
      predictionsAt: now,
      arrivals: List.of(stops[naptanId] ?? const []),
    );
  }

  @override
  Future<NearbyArrivals> nearbyArrivals(List<String> naptanIds) async {
    batchRequests.add(List.of(naptanIds));
    return NearbyArrivals(
      stops: _batch(naptanIds),
      refreshSeconds: refreshSeconds,
    );
  }

  List<StopArrivals?> _batch(List<String> naptanIds) {
    final failure = batchError ?? error;
    if (failure != null) throw failure;
    if (naptanIds.length > maxBatch) {
      throw ServerpodClientInternalServerError();
    }
    final now = _now;
    return [
      for (final id in naptanIds)
        unavailable.contains(id)
            ? null
            : StopArrivals(
                serverTime: now,
                naptanId: id,
                predictionsAt: now,
                arrivals: List.of(stops[id] ?? const []),
              ),
    ];
  }

  @override
  Future<BusJourney> forBus(String plate) async {
    busRequests.add(plate);
    final failure = error;
    if (failure != null) throw failure;
    final now = _now;
    final journey = journeys[plate];
    if (journey != null) return journey.copyWith(serverTime: now);
    return BusJourney(serverTime: now, predictionsAt: now, calls: const []);
  }
}
