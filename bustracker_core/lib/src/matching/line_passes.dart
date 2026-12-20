import 'dart:math' as math;

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/local_projection.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/geo/segment_grid.dart';

/// One pass of a line near a point: the arc length [s] along the line of
/// the closest point on that pass, and how far the point is from it, both
/// in metres.
typedef LinePass = ({double s, double offsetMetres});

/// Finds where a line passes near points: a stop on its route, a traffic
/// camera beside the road.
///
/// A line can pass the same place more than once, as a loop or an
/// out-and-back does, so a point can have several passes. Build one per
/// line and ask it about many points: the line is projected once.
class LinePasses {
  /// Projects [line] once, for any number of [near] calls.
  LinePasses(this.line)
    : _local = [for (final p in line.points) line.projection.toLocal(p)];

  /// The line whose passes are found.
  final RouteLine line;
  final List<LocalPoint> _local;

  /// Every pass of [line] within [maxOffsetMetres] of [point], in order
  /// along the line: each local minimum of the point's distance along it.
  ///
  /// The distance to one segment is convex along it, so a segment holds a
  /// minimum inside it, or at its start when the segment before ends at its
  /// own closest point (or there is none), or at its end when it is the
  /// last.
  List<LinePass> near(GeoPoint point, {double maxOffsetMetres = 40}) {
    final p = line.projection.toLocal(point);
    final passes = <LinePass>[];
    final cumulative = line.cumulativeDistances;
    final last = line.segmentCount - 1;
    var previousT = 1.0;
    for (var j = 0; j <= last; j++) {
      final a = _local[j];
      final b = _local[j + 1];
      final t = closestSegmentParameter(a, b, p);
      final minimum =
          (t > 0 && t < 1) ||
          (t == 0 && previousT == 1) ||
          (t == 1 && j == last);
      previousT = t;
      if (!minimum) continue;
      final offset = math.sqrt(distanceSquaredAt(a, b, t, p));
      if (offset > maxOffsetMetres) continue;
      passes.add((
        s: cumulative[j] + t * (cumulative[j + 1] - cumulative[j]),
        offsetMetres: offset,
      ));
    }
    return passes;
  }
}
