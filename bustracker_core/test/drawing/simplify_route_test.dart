import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../fixtures/route73.dart';
import '../display/display_test_support.dart';

void main() {
  for (final direction in RouteDirection.values) {
    group('route 73 $direction', () {
      final points = route73Points(direction);
      final original = RouteLine(points);
      final route = simplifyRoute(points);
      final line = route.line;

      test('keeps its ends and stays within 3 m', () {
        expect(line.points.first, same(points.first));
        expect(line.points.last, same(points.last));
        expect(line.points.length, lessThan(points.length * 0.6));
        for (final p in points) {
          expect(line.project(p).offsetMetres, lessThanOrEqualTo(3.05));
        }
        expect(route.sourceLength, closeTo(original.length, 1e-6));
        expect(original.length - line.length, inInclusiveRange(0, 20));
      });

      test('maps the server s onto the simplified line', () {
        expect(route.toDisplayS(0), 0);
        expect(route.toDisplayS(route.sourceLength), line.length);
        expect(route.toDisplayS(route.sourceLength + 50), line.length);
        // Exact at each kept vertex.
        for (var i = 0; i < line.points.length; i++) {
          final vertex = line.points[i];
          final k = original.points.indexWhere((p) => identical(p, vertex));
          final sourceS = original.cumulativeDistances[k];
          expect(
            route.toDisplayS(sourceS),
            closeTo(line.cumulativeDistances[i], 1e-6),
          );
          expect(
            route.toSourceS(line.cumulativeDistances[i]),
            closeTo(sourceS, 1e-6),
          );
        }
        // Monotone, and within a few metres of the source position.
        var last = -1.0;
        for (var s = 0.0; s <= route.sourceLength; s += 25) {
          final mapped = route.toDisplayS(s);
          expect(mapped, greaterThanOrEqualTo(last));
          last = mapped;
          final drawn = line.pointAt(mapped);
          expect(distanceMetres(drawn, original.pointAt(s)), lessThan(3.5));
        }
      });

      test('a track draws the server s where the server meant it', () {
        final k = original.points.length * 3 ~/ 4;
        final sourceS = original.cumulativeDistances[k];
        final track = DisplayTrack()
          ..update(
            onRoute(0, sourceS, 0, direction: direction),
            route: route,
          );
        final state = track.stateAt(at(1));
        expect(
          distanceMetres(state.position, original.points[k]),
          lessThan(3.05),
        );
      });
    });
  }

  test('a straight run collapses to its ends', () {
    final points = [for (var x = 0; x <= 1000; x += 100) xy(x.toDouble(), 0)];
    expect(simplifyRoute(points).line.points, [points.first, points.last]);
  });

  test('a turn back on itself is kept', () {
    final points = [xy(0, 0), xy(500, 0), xy(1000, 0), xy(400, 2)];
    expect(simplifyRoute(points).line.points, [
      points[0],
      points[2],
      points[3],
    ]);
  });

  test('fewer than two distinct points is an error', () {
    final p = xy(0, 0);
    expect(() => simplifyRoute([p, p]), throwsArgumentError);
    expect(() => simplifyRoute(<GeoPoint>[]), throwsArgumentError);
  });
}
