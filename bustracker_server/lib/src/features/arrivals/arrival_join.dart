import 'package:bustracker_core/bustracker_core.dart'
    show EtaRange, endsEarlyStopIndex;
import 'package:bustracker_server/src/features/live/live_frame.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/prediction_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';

import 'arrivals_cache.dart';

/// Joins arrival predictions to live positions by plate, at one moment.
///
/// Each prediction gets an [EtaRange]; one whose whole range has passed is
/// left out, and an earliest time before [now] is moved up to [now]. A
/// plate with a vehicle in [frame] gets it attached, and how far it is
/// from the stop along its matched route in [network].
class ArrivalJoin {
  ArrivalJoin({required this.frame, required this.network, required this.now});

  /// How far ahead a trip's last prediction must fall for its absence
  /// beyond to mean the trip ends there. TfL predicts up to about 30
  /// minutes ahead, so a longer trip's predictions stop short of its end
  /// without it ending early.
  static const Duration endsEarlyReach = Duration(minutes: 20);

  /// How far either side of a stop a bus counts as at it: a bus dwelling at
  /// a stop projects a little either side of it.
  static const double atStopTolerance = 30;

  final LiveFrame frame;

  final NetworkSnapshot network;

  /// The answer's `serverTime`, at or just after [frame] was built.
  final DateTime now;

  /// The buses predicted at [naptanId], soonest first, one row per plate
  /// and trip.
  StopArrivals atStop(String naptanId, CachedPredictions cached) {
    final soonest = <(String, String), _Timed>{};
    for (final p in cached.value) {
      final timed = _timed(p, cached.fetchedAt);
      if (timed == null) continue;
      final key = (p.vehicleId, p.tripId);
      final held = soonest[key];
      // A loop route calls twice at a stop on one trip: show the next call.
      if (held == null ||
          p.expectedArrival.isBefore(held.prediction.expectedArrival)) {
        soonest[key] = timed;
      }
    }
    final rows = soonest.values.toList()..sort(_byExpected);
    return StopArrivals(
      serverTime: now,
      naptanId: naptanId,
      predictionsAt: cached.fetchedAt,
      arrivals: [for (final row in rows) _arrival(row)],
    );
  }

  /// Where the bus with [plate] is and the stops ahead on its current trip:
  /// the trip with the soonest prediction, since at a turnaround a bus is
  /// predicted for its next trip as well.
  BusJourney forBus(String plate, CachedPredictions cached) {
    final vehicle = frame[plate];
    final byTrip = <String, List<_Timed>>{};
    for (final p in cached.value) {
      if (p.vehicleId != plate) continue;
      final timed = _timed(p, cached.fetchedAt);
      if (timed != null) (byTrip[p.tripId] ??= []).add(timed);
    }
    List<_Timed> calls = const [];
    for (final trip in byTrip.values) {
      trip.sort(_byExpected);
      if (calls.isEmpty || _byExpected(trip.first, calls.first) < 0) {
        calls = trip;
      }
    }
    return BusJourney(
      serverTime: now,
      predictionsAt: cached.fetchedAt,
      vehicle: vehicle,
      calls: [
        for (final call in calls)
          UpcomingCall(
            naptanId: call.prediction.naptanId,
            stopName:
                network.stop(call.prediction.naptanId)?.name ??
                call.prediction.stationName ??
                call.prediction.naptanId,
            expectedArrival: call.prediction.expectedArrival,
            earliest: call.earliest,
            latest: call.latest,
          ),
      ],
      endsAt: vehicle?.endsAt ?? _endsEarlyAt(calls, vehicle),
    );
  }

  /// [p] with its range, or null when the whole range is before [now].
  _Timed? _timed(Prediction p, DateTime fetchedAt) {
    final range = EtaRange.around(
      expected: p.expectedArrival,
      timeToStation: p.timeToStation,
      predictionAge: now.difference(p.readAt ?? fetchedAt),
    );
    if (range.latest.isBefore(now)) return null;
    return _Timed(
      p,
      earliest: range.earliest.isBefore(now) ? now : range.earliest,
      latest: range.latest,
    );
  }

  StopArrival _arrival(_Timed row) {
    final p = row.prediction;
    final vehicle = frame[p.vehicleId];
    final direction = _direction(p.direction);
    final ahead = _ahead(vehicle, p.lineId, p.naptanId);
    return StopArrival(
      lineId: p.lineId,
      lineName: network.lineName(p.lineId) ?? p.lineName ?? p.lineId,
      direction: direction,
      destination:
          p.destinationName ??
          (direction == null
              ? null
              : network.route(p.lineId, direction)?.terminusName) ??
          '',
      plate: p.vehicleId,
      tripId: p.tripId,
      expectedArrival: p.expectedArrival,
      earliest: row.earliest,
      latest: row.latest,
      vehicle: vehicle,
      stopsAway: ahead?.stops,
      metresAway: ahead?.metres,
    );
  }

  /// How many stops and metres [vehicle] has still to go to [naptanId]
  /// along its matched route on [lineId]: to the first call there not
  /// behind the bus by more than [atStopTolerance]. A stop within
  /// [atStopTolerance] either side of the bus is reached: 0 stops and 0
  /// metres. Null when that cannot be told.
  ({int stops, double metres})? _ahead(
    LiveVehicle? vehicle,
    String lineId,
    String naptanId,
  ) {
    if (vehicle == null || vehicle.lineId != lineId) return null;
    final busS = vehicle.s;
    final direction = vehicle.direction;
    if (busS == null || direction == null) return null;
    final route = network.route(lineId, direction);
    if (route == null) return null;
    final ids = route.stopNaptanIds;
    final stopS = route.stopS;
    var stops = 0;
    for (var i = 0; i < ids.length; i++) {
      final s = stopS[i];
      if (s == null) continue;
      final reached = s <= busS + atStopTolerance;
      if (!reached) stops++;
      if (ids[i] == naptanId && s >= busS - atStopTolerance) {
        return (stops: stops, metres: reached ? 0 : s - busS);
      }
    }
    return null;
  }

  /// The name of the stop where the trip of [calls] ends, when its
  /// predictions stop well within TfL's reach at a stop at least
  /// `endsEarlyMinStops` before the end of its stored route, and not at
  /// the end of a timetabled short route. Null while the route's termini
  /// are not stored, since a short route cannot then be told apart.
  String? _endsEarlyAt(List<_Timed> calls, LiveVehicle? vehicle) {
    if (calls.isEmpty) return null;
    final last = calls.last.prediction;
    if (last.expectedArrival.difference(now) > endsEarlyReach) return null;
    final direction = _direction(last.direction) ?? vehicle?.direction;
    if (direction == null) return null;
    final route = network.route(last.lineId, direction);
    if (route == null) return null;
    final termini = route.terminusNaptanIds;
    if (termini == null) return null;
    final busS =
        vehicle != null &&
            vehicle.lineId == last.lineId &&
            vehicle.direction == direction
        ? vehicle.s
        : null;
    final index = endsEarlyStopIndex(
      stopNaptanIds: route.stopNaptanIds,
      stopS: route.stopS,
      busS: busS ?? double.negativeInfinity,
      destinationRef: last.naptanId,
      terminusNaptanIds: termini,
    );
    if (index == null) return null;
    final naptanId = route.stopNaptanIds[index];
    return network.stop(naptanId)?.name ?? last.stationName ?? naptanId;
  }
}

class _Timed {
  _Timed(this.prediction, {required this.earliest, required this.latest});

  final Prediction prediction;
  final DateTime earliest;
  final DateTime latest;
}

int _byExpected(_Timed a, _Timed b) {
  final pa = a.prediction;
  final pb = b.prediction;
  final byTime = pa.expectedArrival.compareTo(pb.expectedArrival);
  if (byTime != 0) return byTime;
  final byPlate = pa.vehicleId.compareTo(pb.vehicleId);
  if (byPlate != 0) return byPlate;
  final byTrip = pa.tripId.compareTo(pb.tripId);
  if (byTrip != 0) return byTrip;
  return pa.naptanId.compareTo(pb.naptanId);
}

RouteDirection? _direction(TravelDirection? direction) => switch (direction) {
  TravelDirection.outbound => RouteDirection.outbound,
  TravelDirection.inbound => RouteDirection.inbound,
  null => null,
};
