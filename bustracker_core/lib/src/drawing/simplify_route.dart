import 'dart:typed_data';

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/local_projection.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/geo/segment_grid.dart';
import 'package:bustracker_core/src/geo/sorted_search.dart';

/// A route line to draw on, and the mapping from arc length on the line the
/// server measures against (the source) to arc length on [line].
///
/// A simplified line cuts corners, so it is a little shorter than its source
/// and the server's `s` would land too far along it. [toDisplayS] maps it
/// back: piecewise linear between the kept vertices, exact at each of them.
class SimplifiedRoute {
  /// A route drawn on [line] itself: the identity mapping.
  SimplifiedRoute.identity(this.line)
    : sourceLength = line.length,
      _source = null,
      _display = null;

  SimplifiedRoute._(this.line, this.sourceLength, this._source, this._display);

  /// The line to draw on.
  final RouteLine line;

  /// The length of the source line in metres: the range of the server's `s`.
  final double sourceLength;

  // The arc length of each of line's points on the source and on line; null
  // for the identity.
  final Float64List? _source;
  final Float64List? _display;

  /// The arc length on [line] of [sourceS], an arc length on the source
  /// clamped to [0, [sourceLength]].
  double toDisplayS(double sourceS) {
    final source = _source;
    if (source == null) return sourceS.clamp(0.0, line.length);
    return _map(sourceS, source, _display!);
  }

  /// The arc length on the source of [displayS], an arc length on [line]
  /// clamped to [0, line length]: the inverse of [toDisplayS].
  double toSourceS(double displayS) {
    final source = _source;
    if (source == null) return displayS.clamp(0.0, line.length);
    return _map(displayS, _display!, source);
  }

  static double _map(double s, Float64List from, Float64List to) {
    final last = from.length - 1;
    if (s <= 0) return 0;
    if (s >= from[last]) return to[last];
    final found = lastIndexAtOrBelow(from, s, hi: last - 1);
    final i = found < 0 ? 0 : found;
    final span = from[i + 1] - from[i];
    final f = span > 0 ? (s - from[i]) / span : 0.0;
    return to[i] + f * (to[i + 1] - to[i]);
  }
}

/// [points] simplified by Douglas–Peucker, dropping every point the
/// simplified line passes within [toleranceMetres] of, as a
/// [SimplifiedRoute] that maps the server's `s` on [points] onto it.
///
/// Distances are measured in metres in a [LocalProjection] centred on the
/// points, from each point to the nearest point of the segment that
/// replaces it, not to that segment's infinite line, so a route that doubles
/// back on itself keeps its turn. The first and last points are always
/// kept, and the points kept are the input's own instances, in order.
///
/// The app simplifies each route shape once, when it downloads it, so every
/// frame interpolates along fewer segments.
///
/// Throws an [ArgumentError] if [toleranceMetres] is negative or [points]
/// has fewer than two distinct points.
SimplifiedRoute simplifyRoute(
  List<GeoPoint> points, {
  double toleranceMetres = 3,
}) {
  if (!(toleranceMetres >= 0)) {
    throw ArgumentError.value(toleranceMetres, 'toleranceMetres');
  }
  final distinct = <GeoPoint>[];
  for (final p in points) {
    if (distinct.isEmpty || distinct.last != p) distinct.add(p);
  }
  if (distinct.length < 2) {
    throw ArgumentError.value(points, 'points', 'needs two distinct points');
  }
  final keep = _douglasPeucker(distinct, toleranceMetres);
  final kept = <GeoPoint>[];
  final source = <double>[];
  var cumulative = 0.0;
  var k = 0;
  for (var i = 0; i < distinct.length; i++) {
    if (i > 0) cumulative += distanceMetres(distinct[i - 1], distinct[i]);
    if (k < keep.length && keep[k] == i) {
      k++;
      // A tiny loop can bring two kept points together; RouteLine would
      // drop the second, so drop it here too and keep the arrays aligned.
      if (kept.isNotEmpty && kept.last == distinct[i]) continue;
      kept.add(distinct[i]);
      source.add(cumulative);
    }
  }
  if (kept.length < 2) {
    throw ArgumentError.value(points, 'points', 'needs two distinct points');
  }
  final line = RouteLine(kept);
  return SimplifiedRoute._(
    line,
    cumulative,
    Float64List.fromList(source),
    Float64List.fromList(line.cumulativeDistances),
  );
}

/// The indices of [points] that Douglas–Peucker keeps, in order.
List<int> _douglasPeucker(List<GeoPoint> points, double toleranceMetres) {
  if (points.length < 3) return [for (var i = 0; i < points.length; i++) i];
  final projection = LocalProjection.around(points);
  final local = [for (final p in points) projection.toLocal(p)];
  final keep = List<bool>.filled(points.length, false);
  keep[0] = true;
  keep[points.length - 1] = true;
  final toleranceSquared = toleranceMetres * toleranceMetres;

  final stack = <(int, int)>[(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (first, last) = stack.removeLast();
    if (last - first < 2) continue;
    final a = local[first];
    final b = local[last];
    var worst = -1.0;
    var worstIndex = -1;
    for (var i = first + 1; i < last; i++) {
      final p = local[i];
      final d = distanceSquaredAt(a, b, closestSegmentParameter(a, b, p), p);
      if (d > worst) {
        worst = d;
        worstIndex = i;
      }
    }
    if (worst > toleranceSquared) {
      keep[worstIndex] = true;
      stack
        ..add((first, worstIndex))
        ..add((worstIndex, last));
    }
  }
  return [
    for (var i = 0; i < points.length; i++)
      if (keep[i]) i,
  ];
}
