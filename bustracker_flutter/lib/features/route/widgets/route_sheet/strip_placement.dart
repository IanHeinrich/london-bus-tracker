import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show RouteHeadways, lineSpeed, routeHeadways;
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:flutter/foundation.dart' show setEquals;

/// One bus as the strip draws it: its plate, its `s` along the route and
/// whether it is stuck.
typedef StripBus = ({String plate, double s, bool stuck});

/// The buses on a route's strip, the gaps between them and which of them are
/// bunched.
typedef StripPlacement = ({List<StripBus> buses, RouteHeadways headways});

/// The most time a bus the map does not draw is carried on past its fix.
const maxProjection = Duration(seconds: 60);

/// The least speed, in metres per second, a bus must report to count
/// towards the line's speed: slower is standing, at a stand or a light.
const minSpeedSample = 1.0;

const _noHeadways = RouteHeadways(
  gaps: [],
  bunched: {},
  largestHighlighted: null,
);

/// A gap's [time] in whole minutes, rounded down so it never reads longer
/// than it is.
int gapMinutes(Duration time) => time.inMinutes;

/// Places the buses of a line's [fixes], of both directions, that run in
/// [direction] along a strip whose stops are at [stopS] (null for one not on
/// the shape).
///
/// Each is where [drawnAt] says the map draws it now, or else at its fix's
/// `s`, carried on at its speed for the fix's age when it is moving; one
/// with neither is left out. The speed of the whole line, both directions,
/// turns the gaps' metres into minutes.
StripPlacement placeOnStrip(
  List<VehicleFix> fixes, {
  required RouteDirection direction,
  required List<double?> stopS,
  required double? Function(String plate) drawnAt,
}) {
  final known = [for (final s in stopS) ?s];
  final placed = <({LiveVehicle vehicle, double s})>[
    for (final fix in fixes)
      if (fix.vehicle.direction == direction)
        if (drawnAt(fix.vehicle.plate) ??
                _carriedOn(fix, lastStopS: known.lastOrNull)
            case final s?)
          (vehicle: fix.vehicle, s: s),
  ];
  final buses = [
    for (final (:vehicle, :s) in placed)
      (
        plate: vehicle.plate,
        s: s,
        stuck: vehicle.flags.contains(LiveVehicleFlag.stuck),
      ),
  ];
  if (known.isEmpty || placed.length < 2) {
    return (buses: buses, headways: _noHeadways);
  }
  final headways = routeHeadways(
    [
      for (final (:vehicle, :s) in placed)
        (id: vehicle.plate, s: s, moving: _moving(vehicle)),
    ],
    firstStopS: known.first,
    lastStopS: known.last,
    speed: lineSpeed([
      for (final (:vehicle, answeredAt: _) in fixes)
        if (_moving(vehicle) && (vehicle.v ?? 0) >= minSpeedSample) vehicle.v,
    ]),
  );
  return (buses: buses, headways: headways);
}

/// Whether [vehicle] is neither stale nor stuck.
bool _moving(LiveVehicle vehicle) =>
    !vehicle.flags.contains(LiveVehicleFlag.stale) &&
    !vehicle.flags.contains(LiveVehicleFlag.stuck);

/// [fix]'s `s`, carried on at its speed for its age when it is moving: at
/// most [maxProjection], and never past [lastStopS].
double? _carriedOn(VehicleFix fix, {required double? lastStopS}) {
  final vehicle = fix.vehicle;
  final s = vehicle.s;
  final v = vehicle.v;
  if (s == null || v == null || !(v > 0) || !_moving(vehicle)) return s;
  final age = fix.answeredAt.ageOf(vehicle.recordedAt);
  final seconds =
      (age < maxProjection ? age : maxProjection).inMicroseconds / 1e6;
  final projected = s + v * seconds;
  if (lastStopS == null) return projected;
  return math.max(s, math.min(projected, lastStopS));
}

/// Whether [a] and [b] look the same on the strip: no bus a metre or more
/// away, and the gaps' labels unchanged.
bool samePlacement(StripPlacement a, StripPlacement b) {
  if (a.buses.length != b.buses.length) return false;
  for (var i = 0; i < a.buses.length; i++) {
    final (x, y) = (a.buses[i], b.buses[i]);
    if (x.plate != y.plate || x.stuck != y.stuck || (x.s - y.s).abs() >= 1) {
      return false;
    }
  }
  final (p, q) = (a.headways, b.headways);
  int? minutes(Duration? time) => time == null ? null : gapMinutes(time);
  if (!setEquals(p.bunched, q.bunched) ||
      minutes(p.largestHighlighted) != minutes(q.largestHighlighted) ||
      p.gaps.length != q.gaps.length) {
    return false;
  }
  for (var i = 0; i < p.gaps.length; i++) {
    final (x, y) = (p.gaps[i], q.gaps[i]);
    if (x.behindId != y.behindId ||
        x.aheadId != y.aheadId ||
        x.highlighted != y.highlighted ||
        x.bunched != y.bunched ||
        minutes(x.time) != minutes(y.time)) {
      return false;
    }
  }
  return true;
}
