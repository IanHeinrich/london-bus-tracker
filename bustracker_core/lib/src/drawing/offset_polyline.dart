import 'dart:math' as math;
import 'dart:typed_data';

/// The miter limit [offsetPolylineInto] uses unless told otherwise: a corner
/// whose miter would reach more than twice the offset from the vertex, a
/// change of direction of more than 120 degrees, is bevelled.
///
/// Two keeps every strand of a bundle within twice its offset of the road
/// at any corner, so a hairpin does not spike it out across the map, while
/// ordinary street corners, up to a right angle and well past, keep their
/// sharp miter.
const double defaultMiterLimit = 2;

/// How far strand [index] of [count] sits from the centre of its bundle,
/// for strands [strandWidth] apart: `(index - (count - 1) / 2) *
/// strandWidth`, positive to the left of the direction of travel as
/// [offsetPolylineInto] takes it.
///
/// So the strands of a bundle are centred on the road, and strand 0 is the
/// rightmost. A bundle's strand i is its road offset by
/// `strandOffset(i, n, strandWidth)`.
double strandOffset(int index, int count, double strandWidth) =>
    (index - (count - 1) / 2) * strandWidth;

/// The length an output list needs for [offsetPolylineInto] to offset a
/// polyline of [pointCount] points: two doubles for each of the two points
/// a bevel can give at every interior vertex, and one at each end.
int offsetPolylineCapacity(int pointCount) =>
    pointCount < 2 ? 0 : 4 * pointCount - 4;

/// Writes the polyline [xy] offset sideways by [distance] into [out] and
/// returns the number of points written; both lists hold x and y
/// interleaved.
///
/// The polyline is already projected to a plane whose y grows downwards,
/// as screen and Web Mercator world pixels do. A positive [distance] moves
/// it to the left of its direction of travel as seen on screen, so a
/// bundle's strands are drawn by offsetting its one projected road by each
/// [strandOffset]. (With y growing upwards it would be to the right.)
///
/// Each vertex moves along the bisector of the segments either side of it,
/// to where both offset segments meet (a miter join), so the offset stays
/// [distance] from every segment. Past [miterLimit] times [distance], a
/// sharp turn, the vertex gives two points instead, one square off each
/// segment (a bevel), so the strand does not spike out. Inside a sharp
/// turn a bevel makes a small loop back, which a stroke hides.
///
/// A segment shorter than [minSegmentLength] has no reliable direction and
/// its far end is skipped: repeated points cost nothing. A polyline with no
/// longer segment gives no points.
///
/// Nothing is allocated, so the painter can keep one [out] per bundle (at
/// least [offsetPolylineCapacity] long) and refill it whenever the zoom
/// changes, then translate the result while panning.
///
/// Throws an [ArgumentError] if [xy] has an odd length, [miterLimit] is
/// less than 1, or [out] is shorter than [offsetPolylineCapacity].
int offsetPolylineInto(
  Float64List xy,
  double distance,
  Float64List out, {
  double miterLimit = defaultMiterLimit,
  double minSegmentLength = 1e-6,
}) {
  if (xy.length.isOdd) {
    throw ArgumentError.value(xy.length, 'xy', 'has an odd length');
  }
  if (!(miterLimit >= 1)) {
    throw ArgumentError.value(miterLimit, 'miterLimit', 'is less than 1');
  }
  final n = xy.length >> 1;
  if (out.length < offsetPolylineCapacity(n)) {
    throw ArgumentError.value(out.length, 'out', 'is too short');
  }
  final minSquared = minSegmentLength * minSegmentLength;
  // 1 + cos of the turn below which the miter is longer than miterLimit:
  // the miter reaches distance * sqrt(2 / (1 + cos)).
  final bevelBelow = 2 / (miterLimit * miterLimit);

  // The vertex the offset has reached and the unit left normal of the
  // segment that reached it.
  var bx = n > 0 ? xy[0] : 0.0;
  var by = n > 0 ? xy[1] : 0.0;
  var nx = 0.0;
  var ny = 0.0;
  var w = 0;
  for (var k = 1; k < n; k++) {
    final cx = xy[2 * k];
    final cy = xy[2 * k + 1];
    final dx = cx - bx;
    final dy = cy - by;
    final lengthSquared = dx * dx + dy * dy;
    if (!(lengthSquared >= minSquared) || lengthSquared == 0) continue;
    final length = math.sqrt(lengthSquared);
    final mx = dy / length;
    final my = -dx / length;
    if (w == 0) {
      out[w++] = bx + distance * mx;
      out[w++] = by + distance * my;
    } else {
      final denominator = 1 + nx * mx + ny * my;
      if (denominator < bevelBelow) {
        out[w++] = bx + distance * nx;
        out[w++] = by + distance * ny;
        out[w++] = bx + distance * mx;
        out[w++] = by + distance * my;
      } else {
        final scale = distance / denominator;
        out[w++] = bx + scale * (nx + mx);
        out[w++] = by + scale * (ny + my);
      }
    }
    bx = cx;
    by = cy;
    nx = mx;
    ny = my;
  }
  if (w == 0) return 0;
  out[w++] = bx + distance * nx;
  out[w++] = by + distance * ny;
  return w >> 1;
}
