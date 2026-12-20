import 'geo_point.dart';
import 'local_projection.dart';
import 'segment_grid.dart';
import 'sorted_search.dart';

/// Where a point lands on a [RouteLine]: the closest point on the line.
class LineProjection {
  /// Creates a projection result.
  const LineProjection({
    required this.s,
    required this.offsetMetres,
    required this.point,
  });

  /// Arc length along the line to the closest point, in metres from the start.
  final double s;

  /// Distance from the projected point to the closest point, in metres.
  final double offsetMetres;

  /// The closest point on the line.
  final GeoPoint point;

  @override
  String toString() => 'LineProjection(s: $s, offsetMetres: $offsetMetres)';
}

/// An ordered polyline, such as one direction of a bus route, measured by
/// arc length `s` in metres from its first point.
///
/// Segment lengths and so `s` are great-circle distances ([distanceMetres]).
/// Finding the closest point is done in a [LocalProjection] centred on the
/// line, with a [SegmentGrid] so a query does not scan every segment.
class RouteLine {
  /// Builds a line through [points] in order.
  ///
  /// Consecutive duplicate points are dropped. [projection] defaults to one
  /// centred on the points. [cellSizeMetres] sets the spatial index's cell.
  ///
  /// Throws an [ArgumentError] if fewer than two distinct points remain.
  factory RouteLine(
    List<GeoPoint> points, {
    LocalProjection? projection,
    double cellSizeMetres = 200,
  }) {
    final distinct = <GeoPoint>[];
    for (final p in points) {
      if (distinct.isEmpty || distinct.last != p) distinct.add(p);
    }
    if (distinct.length < 2) {
      throw ArgumentError.value(points, 'points', 'needs two distinct points');
    }
    final proj = projection ?? LocalProjection.around(distinct);
    final local = [for (final p in distinct) proj.toLocal(p)];
    final cumulative = <double>[0];
    final headings = <double>[];
    for (var i = 0; i < distinct.length - 1; i++) {
      final a = distinct[i];
      final b = distinct[i + 1];
      cumulative.add(cumulative.last + distanceMetres(a, b));
      headings.add(bearingDegrees(a, b));
    }
    return RouteLine._(
      List.unmodifiable(distinct),
      proj,
      List.unmodifiable(local),
      List.unmodifiable(cumulative),
      headings,
      SegmentGrid(local, cellSizeMetres: cellSizeMetres),
    );
  }

  RouteLine._(
    this.points,
    this.projection,
    this._local,
    this.cumulativeDistances,
    this._headings,
    this._grid,
  );

  /// The line's points in order, without consecutive duplicates.
  final List<GeoPoint> points;

  /// The plane in which closest points are found.
  final LocalProjection projection;

  /// The arc length at each of [points]: the first is 0, the last is
  /// [length].
  final List<double> cumulativeDistances;

  final List<LocalPoint> _local;
  final List<double> _headings;
  final SegmentGrid _grid;

  /// Total length in metres.
  double get length => cumulativeDistances.last;

  /// The number of segments, one fewer than the number of [points].
  int get segmentCount => points.length - 1;

  /// The point at arc length [s], clamped to the ends of the line.
  GeoPoint pointAt(double s) {
    final i = _segmentAt(s);
    final t = _parameterAt(i, s);
    final a = points[i];
    final b = points[i + 1];
    return GeoPoint(a.lat + t * (b.lat - a.lat), a.lon + t * (b.lon - a.lon));
  }

  /// The heading at arc length [s], in degrees clockwise from north in
  /// [0, 360).
  ///
  /// At a vertex this is the heading of the segment leaving it, except at
  /// the end of the line, which takes the last segment's heading.
  double headingAt(double s) => _headings[_segmentAt(s)];

  /// The point on the line closest to [p].
  LineProjection project(GeoPoint p) {
    final hit = _grid.nearest(projection.toLocal(p));
    return _result(p, hit.segment, hit.t);
  }

  /// The point on the line closest to [p] with arc length between [fromS]
  /// and [toS].
  ///
  /// The range is clamped to the line, so one lying wholly beyond an end
  /// gives that end. Scans the segments in range, so keep it short.
  ///
  /// Throws an [ArgumentError] if [fromS] is greater than [toS].
  LineProjection projectWithin(GeoPoint p, double fromS, double toS) {
    if (fromS > toS) {
      throw ArgumentError('fromS ($fromS) is greater than toS ($toS)');
    }
    final lo = fromS.clamp(0.0, length);
    final hi = toS.clamp(0.0, length);
    final q = projection.toLocal(p);
    var bestSegment = _segmentAt(lo);
    var bestT = _parameterAt(bestSegment, lo);
    var best = double.infinity;
    final last = _segmentAt(hi);
    for (var i = bestSegment; i <= last; i++) {
      final start = cumulativeDistances[i];
      final segmentLength = cumulativeDistances[i + 1] - start;
      final tLo = segmentLength == 0
          ? 0.0
          : ((lo - start) / segmentLength).clamp(0.0, 1.0);
      final tHi = segmentLength == 0
          ? 0.0
          : ((hi - start) / segmentLength).clamp(0.0, 1.0);
      if (tLo > tHi) continue;
      final a = _local[i];
      final b = _local[i + 1];
      final t = closestSegmentParameter(a, b, q).clamp(tLo, tHi);
      final d = distanceSquaredAt(a, b, t, q);
      if (d < best) {
        best = d;
        bestSegment = i;
        bestT = t;
      }
    }
    return _result(p, bestSegment, bestT);
  }

  LineProjection _result(GeoPoint p, int segment, double t) {
    // The start of the segment leaving a vertex, so its `s` is exactly the
    // vertex's and [headingAt] there takes that segment.
    if (t == 1 && segment < segmentCount - 1) {
      segment += 1;
      t = 0;
    }
    final start = cumulativeDistances[segment];
    final end = cumulativeDistances[segment + 1];
    final a = points[segment];
    final b = points[segment + 1];
    final point = GeoPoint(
      a.lat + t * (b.lat - a.lat),
      a.lon + t * (b.lon - a.lon),
    );
    return LineProjection(
      s: start + t * (end - start),
      offsetMetres: distanceMetres(p, point),
      point: point,
    );
  }

  /// The segment holding arc length [s]: the last one starting at or before
  /// it, capped at the final segment.
  int _segmentAt(double s) {
    final i = lastIndexAtOrBelow(cumulativeDistances, s, hi: segmentCount - 1);
    return i < 0 ? 0 : i;
  }

  double _parameterAt(int segment, double s) {
    final start = cumulativeDistances[segment];
    final segmentLength = cumulativeDistances[segment + 1] - start;
    if (segmentLength == 0) return 0;
    return ((s - start) / segmentLength).clamp(0.0, 1.0);
  }
}
