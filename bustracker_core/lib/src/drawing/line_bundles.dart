import 'dart:math' as math;

import 'package:bustracker_core/src/drawing/offset_polyline.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/geo/sorted_search.dart';
import 'package:bustracker_core/src/matching/stop_arc_lengths.dart';

/// A stop a line calls at, as [bundleLines] takes it.
class BundleStop {
  /// Creates the stop with NaPTAN id [id] standing at [position].
  const BundleStop(this.id, this.position);

  /// The stop's NaPTAN id. Two lines share a stretch of road when they
  /// call at the same two stops one after the other, so this, not the
  /// position, is what is compared.
  final String id;

  /// Where the stop stands, used to cut its line there.
  final GeoPoint position;

  @override
  String toString() => 'BundleStop($id)';
}

/// One line in one direction to draw, as [bundleLines] takes it.
class BundleLine<K> {
  /// Creates a line known to the caller as [key], drawn along [line] and
  /// calling at [stops] in order.
  const BundleLine({
    required this.key,
    required this.line,
    required this.stops,
  });

  /// The caller's name for the line, such as its id and direction; handed
  /// back in [LineBundle.lines] so the painter can pick its colour.
  final K key;

  /// The shape to draw, usually the simplified line the map already draws
  /// buses on.
  final RouteLine line;

  /// The stops the line calls at, in calling order.
  final List<BundleStop> stops;
}

/// A stretch of road drawn once, as a strand per line side by side.
class LineBundle<K> {
  /// Creates a bundle along [points] carrying [lines], in strand order.
  const LineBundle(this.points, this.lines);

  /// The road the bundle follows, in the direction every one of its lines
  /// travels. Two or more points.
  final List<GeoPoint> points;

  /// The lines drawn along [points], ordered by their place in the input
  /// to [bundleLines]: the line at index i is strand i of `lines.length`,
  /// offset by [strandOffset].
  final List<K> lines;

  @override
  String toString() => 'LineBundle($lines, ${points.length} points)';
}

/// [lines] as bundles: every stretch of road that several of them share
/// drawn once, as one strand per line side by side, like a Tube map.
///
/// A shared stretch is found by stops, not by comparing shapes. Each line
/// is cut where its stops land on it ([stopArcLengths]), giving a piece per
/// pair of consecutive stops, and pieces of different lines between the
/// same two stops, in the same order, are one stretch. Comparing NaPTAN ids
/// is exact where comparing two traced shapes of one road is not. The
/// stretch is drawn along the piece of the first line, in input order, that
/// has it. Consecutive stretches of a line that carry the same set of lines
/// are joined into one bundle, so the painter draws a few long paths rather
/// than one per pair of stops. The shape before a line's first stop and
/// after its last is its own, and a line that shares nothing comes out as a
/// bundle of one.
///
/// Every bundle orders its lines by their place in [lines], so the same
/// line is always on the same side of the same other line and two strands
/// never swap within or between bundles. That is not the least crossing
/// order: a line that leaves a bundle on the side away from its strand
/// crosses the strands between, once, where it leaves (and likewise where
/// it joins). With a stop or route selected there are a handful of lines
/// and the caller can put them in a sensible order, such as by line
/// number, so a crossing is rare and short; ordering by where each line
/// branches is a later refinement if it shows.
///
/// What is not bundled, by design:
///
/// * A line that skips a stop another calls at (A, B, C against A, C)
///   shares nothing over that stretch: the pairs differ. The two are drawn
///   apart there, one over the other.
/// * The two directions of a road call at different stops, so they never
///   bundle, and each keeps its own side of the road.
/// * A stop [stopArcLengths] cannot place, too far from the line or out of
///   order along it, is left out, so the pair either side of it spans it
///   and does not match the other lines'.
///
/// A line that calls at a stop twice, as a loop does, keys each pair by its
/// occurrence: its second A to B is a different stretch from its first,
/// and matches another line's second A to B, not its first. A stop that
/// projects a little behind the one before it is cut at that stop's place,
/// so no piece runs backwards; a piece of zero length is dropped.
///
/// Where a line leaves a bundle its strand steps sideways to its new place,
/// and the shared stretch is cut at the first line's stop positions, which
/// may lie a few metres from another line's: both show at a junction as a
/// small step. [maxStopOffsetMetres] is handed to [stopArcLengths].
List<LineBundle<K>> bundleLines<K>(
  List<BundleLine<K>> lines, {
  double maxStopOffsetMetres = 40,
}) {
  final stretches = <Object, _Stretch>{};
  final routes = <List<_Stretch>>[];
  for (var i = 0; i < lines.length; i++) {
    final input = lines[i];
    final line = input.line;
    final route = <_Stretch>[];
    routes.add(route);

    void add(Object key, double from, double to) {
      if (!(to > from)) return;
      final stretch = stretches[key];
      if (stretch != null) {
        stretch.lines.add(i);
        route.add(stretch);
      } else {
        final created = _Stretch(_slice(line, from, to), [i]);
        stretches[key] = created;
        route.add(created);
      }
    }

    final arcs = stopArcLengths(line, [
      for (final stop in input.stops) stop.position,
    ], maxOffsetMetres: maxStopOffsetMetres);
    final ids = <String>[];
    final cuts = <double>[];
    var floor = 0.0;
    for (var k = 0; k < arcs.length; k++) {
      final s = arcs[k];
      if (s == null) continue;
      floor = math.max(floor, math.min(s, line.length));
      ids.add(input.stops[k].id);
      cuts.add(floor);
    }
    if (cuts.isEmpty) {
      add((i, _End.only), 0, line.length);
      continue;
    }
    add((i, _End.lead), 0, cuts.first);
    final seen = <(String, String), int>{};
    for (var k = 1; k < ids.length; k++) {
      final pair = (ids[k - 1], ids[k]);
      final occurrence = seen[pair] ?? 0;
      seen[pair] = occurrence + 1;
      add((pair.$1, pair.$2, occurrence), cuts[k - 1], cuts[k]);
    }
    add((i, _End.tail), cuts.last, line.length);
  }

  // A stretch is first reached on the route of the lowest line it carries,
  // whose piece is its shape, so the stretches joined on one route are
  // consecutive pieces of one line and meet end to end.
  final bundles = <LineBundle<K>>[];
  for (final route in routes) {
    var k = 0;
    while (k < route.length) {
      final first = route[k++];
      if (first.drawn) continue;
      first.drawn = true;
      final points = [...first.points];
      while (k < route.length &&
          !route[k].drawn &&
          _sameLines(route[k].lines, first.lines)) {
        final next = route[k++];
        next.drawn = true;
        points.addAll(next.points.skip(1));
      }
      bundles.add(
        LineBundle(
          List.unmodifiable(points),
          List.unmodifiable([for (final j in first.lines) lines[j].key]),
        ),
      );
    }
  }
  return bundles;
}

/// Which of a line's own pieces a key names: the shape before its first
/// stop, after its last, or all of it when no stop lands.
enum _End { lead, tail, only }

/// One stretch of road and the lines that run along it, by input index in
/// ascending order.
class _Stretch {
  _Stretch(this.points, this.lines);

  final List<GeoPoint> points;
  final List<int> lines;

  /// Whether a bundle already holds this stretch.
  bool drawn = false;
}

bool _sameLines(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The part of [line] from arc length [from] to [to], with [from] < [to]:
/// the points at both ends and every vertex strictly between.
List<GeoPoint> _slice(RouteLine line, double from, double to) {
  final cumulative = line.cumulativeDistances;
  final firstPast = lastIndexAtOrBelow(cumulative, from) + 1;
  final points = [line.pointAt(from)];
  for (var j = firstPast; j < cumulative.length && cumulative[j] < to; j++) {
    points.add(line.points[j]);
  }
  points.add(line.pointAt(to));
  return points;
}
