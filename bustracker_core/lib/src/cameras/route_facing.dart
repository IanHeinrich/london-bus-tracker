import 'dart:math' as math;

import 'package:bustracker_core/src/geo/route_line.dart';

/// How nearly a camera facing [facingDegrees] (clockwise from north) looks
/// along [line] at arc length [s]: the smallest angle, in degrees from 0 to
/// 90, between the facing and the line's way at [s].
///
/// The line's way is taken three times: the incoming leg, from
/// [legMetres] before [s] to [s]; the outgoing leg, from [s] to
/// [legMetres] after it; and the segment at [s] itself. The legs matter at
/// a junction where the line turns: a camera there may look along the road
/// the line arrives on or the one it leaves by. A leg is shorter at either
/// end of the line, and none is taken where it would have no length.
///
/// Each angle is folded to 0..90, so a camera looking with the traffic and
/// one looking against it both give 0, and one looking straight across
/// gives 90.
double facingAngleToRoute(
  RouteLine line,
  double s,
  double facingDegrees, {
  double legMetres = 40,
}) {
  final at = s.clamp(0.0, line.length);
  final here = line.projection.toLocal(line.pointAt(at));
  var best = _folded(facingDegrees, line.headingAt(at));
  for (final end in [at - legMetres, at + legMetres]) {
    final there = line.projection.toLocal(
      line.pointAt(end.clamp(0.0, line.length)),
    );
    final dx = there.x - here.x;
    final dy = there.y - here.y;
    if (dx == 0 && dy == 0) continue;
    final bearing = math.atan2(dx, dy) * 180 / math.pi;
    best = math.min(best, _folded(facingDegrees, bearing));
  }
  return best;
}

/// The angle between bearings [a] and [b] in degrees, ignoring which way
/// along the line each points: 0..90.
double _folded(double a, double b) {
  final d = (a - b) % 180;
  return math.min(d, 180 - d);
}
