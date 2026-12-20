import 'dart:math' as math;
import 'dart:typed_data';

import 'local_projection.dart';

/// The parameter t in [0, 1] of the point on segment [a]-[b] closest to [p].
///
/// A zero-length segment gives 0.
double closestSegmentParameter(LocalPoint a, LocalPoint b, LocalPoint p) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  final lengthSquared = dx * dx + dy * dy;
  if (lengthSquared == 0) return 0;
  final t = ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared;
  return t.clamp(0.0, 1.0);
}

/// The squared distance from [p] to the point at parameter [t] on [a]-[b].
double distanceSquaredAt(LocalPoint a, LocalPoint b, double t, LocalPoint p) {
  final x = a.x + t * (b.x - a.x) - p.x;
  final y = a.y + t * (b.y - a.y) - p.y;
  return x * x + y * y;
}

/// The closest point found by [SegmentGrid.nearest].
typedef SegmentHit = ({int segment, double t});

/// A uniform grid over a polyline's segments for nearest-segment queries.
///
/// Each segment is registered in every cell its bounding box touches, so a
/// segment absent from a block of cells lies wholly outside it. A query
/// searches square rings of cells outwards from the query point and stops
/// once the best distance is no larger than the distance to the edge of the
/// searched block, which makes the answer exact.
class SegmentGrid {
  /// Indexes the segments between consecutive [vertices] in cells of
  /// [cellSizeMetres].
  ///
  /// Throws an [ArgumentError] for fewer than two vertices or a cell size
  /// that is not positive.
  factory SegmentGrid(
    List<LocalPoint> vertices, {
    required double cellSizeMetres,
  }) {
    if (vertices.length < 2) {
      throw ArgumentError.value(vertices, 'vertices', 'needs two or more');
    }
    if (!(cellSizeMetres > 0)) {
      throw ArgumentError.value(cellSizeMetres, 'cellSizeMetres');
    }
    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    for (final v in vertices) {
      minX = math.min(minX, v.x);
      minY = math.min(minY, v.y);
      maxX = math.max(maxX, v.x);
      maxY = math.max(maxY, v.y);
    }
    final columns = ((maxX - minX) / cellSizeMetres).floor() + 1;
    final rows = ((maxY - minY) / cellSizeMetres).floor() + 1;
    final segmentCount = vertices.length - 1;

    int column(double x) =>
        ((x - minX) / cellSizeMetres).floor().clamp(0, columns - 1);
    int row(double y) =>
        ((y - minY) / cellSizeMetres).floor().clamp(0, rows - 1);

    final counts = Int32List(columns * rows + 1);
    void forEachCell(int segment, void Function(int cell) visit) {
      final a = vertices[segment];
      final b = vertices[segment + 1];
      final c0 = column(math.min(a.x, b.x));
      final c1 = column(math.max(a.x, b.x));
      final r0 = row(math.min(a.y, b.y));
      final r1 = row(math.max(a.y, b.y));
      for (var r = r0; r <= r1; r++) {
        for (var c = c0; c <= c1; c++) {
          visit(r * columns + c);
        }
      }
    }

    for (var s = 0; s < segmentCount; s++) {
      forEachCell(s, (cell) => counts[cell + 1]++);
    }
    for (var i = 1; i < counts.length; i++) {
      counts[i] += counts[i - 1];
    }
    final cellSegments = Int32List(counts.last);
    final fill = Int32List.fromList(counts);
    for (var s = 0; s < segmentCount; s++) {
      forEachCell(s, (cell) => cellSegments[fill[cell]++] = s);
    }
    return SegmentGrid._(
      List.unmodifiable(vertices),
      cellSizeMetres,
      minX,
      minY,
      columns,
      rows,
      counts,
      cellSegments,
    );
  }

  SegmentGrid._(
    this._vertices,
    this.cellSizeMetres,
    this._minX,
    this._minY,
    this._columns,
    this._rows,
    this._cellStart,
    this._cellSegments,
  );

  final List<LocalPoint> _vertices;
  final double _minX;
  final double _minY;
  final int _columns;
  final int _rows;
  final Int32List _cellStart;
  final Int32List _cellSegments;

  /// The width and height of a cell in metres.
  final double cellSizeMetres;

  /// The segment point closest to [p], searching outwards from its cell.
  ///
  /// A point further from the grid than its own width plus height, such as
  /// a bogus fix at (0, 0), is answered by scanning every segment instead.
  SegmentHit nearest(LocalPoint p) {
    var bestSegment = 0;
    var bestT = 0.0;
    var best = double.infinity;

    void visitSegment(int s) {
      final a = _vertices[s];
      final b = _vertices[s + 1];
      final t = closestSegmentParameter(a, b, p);
      final d = distanceSquaredAt(a, b, t, p);
      if (d < best || (d == best && s < bestSegment)) {
        best = d;
        bestSegment = s;
        bestT = t;
      }
    }

    final width = _columns * cellSizeMetres;
    final height = _rows * cellSizeMetres;
    final outsideX = math.max(
      0.0,
      math.max(_minX - p.x, p.x - (_minX + width)),
    );
    final outsideY = math.max(
      0.0,
      math.max(_minY - p.y, p.y - (_minY + height)),
    );
    if (outsideX + outsideY > width + height) {
      for (var s = 0; s < _vertices.length - 1; s++) {
        visitSegment(s);
      }
      return (segment: bestSegment, t: bestT);
    }

    final cx = ((p.x - _minX) / cellSizeMetres).floor();
    final cy = ((p.y - _minY) / cellSizeMetres).floor();
    final firstRing = math.max(
      math.max(0 - cx, cx - (_columns - 1)),
      math.max(0 - cy, cy - (_rows - 1)),
    );
    final lastRing = math.max(
      math.max(cx.abs(), (cx - (_columns - 1)).abs()),
      math.max(cy.abs(), (cy - (_rows - 1)).abs()),
    );

    void visitCell(int c, int r) {
      final cell = r * _columns + c;
      for (var i = _cellStart[cell]; i < _cellStart[cell + 1]; i++) {
        visitSegment(_cellSegments[i]);
      }
    }

    void visitRow(int r, int c0, int c1) {
      if (r < 0 || r >= _rows) return;
      for (var c = c0; c <= c1; c++) {
        visitCell(c, r);
      }
    }

    void visitColumn(int c, int r0, int r1) {
      if (c < 0 || c >= _columns) return;
      for (var r = r0; r <= r1; r++) {
        visitCell(c, r);
      }
    }

    for (var ring = math.max(0, firstRing); ring <= lastRing; ring++) {
      if (ring > 0 && best.isFinite) {
        final inner = ring - 1;
        final gap = math.min(
          math.min(
            p.x - (_minX + (cx - inner) * cellSizeMetres),
            _minX + (cx + inner + 1) * cellSizeMetres - p.x,
          ),
          math.min(
            p.y - (_minY + (cy - inner) * cellSizeMetres),
            _minY + (cy + inner + 1) * cellSizeMetres - p.y,
          ),
        );
        if (best <= gap * gap) break;
      }
      final c0 = math.max(0, cx - ring);
      final c1 = math.min(_columns - 1, cx + ring);
      visitRow(cy - ring, c0, c1);
      if (ring == 0) continue;
      visitRow(cy + ring, c0, c1);
      final r0 = math.max(0, cy - ring + 1);
      final r1 = math.min(_rows - 1, cy + ring - 1);
      visitColumn(cx - ring, r0, r1);
      visitColumn(cx + ring, r0, r1);
    }
    return (segment: bestSegment, t: bestT);
  }
}
