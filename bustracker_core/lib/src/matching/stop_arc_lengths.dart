import 'dart:math' as math;

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/line_passes.dart';

/// The arc length along [line] of each of [stops], given in calling order,
/// in metres; null for a stop that cannot be placed on the line.
///
/// Projecting each stop to its nearest point fails where a line passes the
/// same place twice, as a loop or an out-and-back does: a stop called on
/// the first pass can be nearer the second. So the stops are placed
/// together, in calling order, each searched for forward of the last:
///
/// * A stop's candidates are each pass of the line within
///   [maxOffsetMetres] of it: every local minimum of its distance along the
///   line.
/// * The placement chosen has the smallest total offset, counting a stop
///   left unplaced as [maxOffsetMetres], among those where each placed stop
///   is no more than [backtrackToleranceMetres] behind the one placed
///   before it. So a stop that is off the line, or near it only on a pass
///   that would skip the stops after it, is left null rather than dragging
///   them along.
///
/// The result is non-decreasing in calling order: a stop placed up to
/// [backtrackToleranceMetres] behind the one before it (two stops on
/// opposite sides of the road, say) is given that stop's arc length.
List<double?> stopArcLengths(
  RouteLine line,
  List<GeoPoint> stops, {
  double maxOffsetMetres = 40,
  double backtrackToleranceMetres = 10,
}) {
  if (stops.isEmpty) return const [];
  final passes = LinePasses(line);
  final candidates = [
    for (final stop in stops)
      passes.near(stop, maxOffsetMetres: maxOffsetMetres),
  ];

  // best[i][c]: the least cost of placing stops 0..i with stop i on its
  // candidate c; from[i][c] the stop and candidate placed before it, or
  // null when none was.
  final skip = maxOffsetMetres;
  final best = <List<double>>[];
  final from = <List<(int, int)?>>[];
  for (var i = 0; i < stops.length; i++) {
    final costs = <double>[];
    final links = <(int, int)?>[];
    for (final candidate in candidates[i]) {
      var cost = i * skip;
      (int, int)? link;
      for (var k = 0; k < i; k++) {
        final gap = (i - k - 1) * skip;
        for (var c = 0; c < candidates[k].length; c++) {
          if (candidates[k][c].s - backtrackToleranceMetres > candidate.s) {
            continue;
          }
          final via = best[k][c] + gap;
          if (via < cost) {
            cost = via;
            link = (k, c);
          }
        }
      }
      costs.add(cost + candidate.offsetMetres);
      links.add(link);
    }
    best.add(costs);
    from.add(links);
  }

  var total = stops.length * skip;
  (int, int)? last;
  for (var i = 0; i < stops.length; i++) {
    final after = (stops.length - 1 - i) * skip;
    for (var c = 0; c < candidates[i].length; c++) {
      if (best[i][c] + after < total) {
        total = best[i][c] + after;
        last = (i, c);
      }
    }
  }

  final result = List<double?>.filled(stops.length, null);
  for (var at = last; at != null; at = from[at.$1][at.$2]) {
    result[at.$1] = candidates[at.$1][at.$2].s;
  }
  var floor = 0.0;
  for (var i = 0; i < result.length; i++) {
    final s = result[i];
    if (s == null) continue;
    floor = math.max(floor, s);
    result[i] = floor;
  }
  return result;
}
