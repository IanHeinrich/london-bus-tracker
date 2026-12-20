import 'dart:math' as math;

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/local_projection.dart';
import 'package:bustracker_core/src/geo/segment_grid.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../fixtures/route73.dart';
import '../support/plane.dart';

void main() {
  group('an L-shaped line, 1 km east then 1 km north', () {
    final line = lineThrough([(0, 0), (1000, 0), (1000, 1000)]);

    test('measures its length and cumulative distances', () {
      expect(line.length, closeTo(2000, 0.5));
      expect(line.cumulativeDistances, hasLength(3));
      expect(line.cumulativeDistances.first, 0);
      expect(line.cumulativeDistances[1], closeTo(1000, 0.5));
    });

    test('pointAt walks along the line and clamps at the ends', () {
      expect(distanceMetres(line.pointAt(500), xy(500, 0)), lessThan(0.5));
      expect(distanceMetres(line.pointAt(1500), xy(1000, 500)), lessThan(0.5));
      expect(line.pointAt(-10), line.points.first);
      expect(
        distanceMetres(line.pointAt(1e9), line.points.last),
        lessThan(1e-6),
      );
    });

    test('headingAt follows each segment, taking the next one at a vertex', () {
      expect(line.headingAt(500), closeTo(90, 0.01));
      expect(line.headingAt(1500), closeTo(0, 0.01));
      expect(line.headingAt(line.cumulativeDistances[1]), closeTo(0, 0.01));
      expect(line.headingAt(-5), closeTo(90, 0.01));
      expect(line.headingAt(line.length + 5), closeTo(0, 0.01));
    });

    test('a point closest to a vertex takes the segment leaving it', () {
      final p = line.project(xy(1100, -100));
      expect(p.s, closeTo(1000, 0.5));
      expect(line.headingAt(p.s), closeTo(0, 0.01));
    });

    test('projects a nearby point onto the closest segment', () {
      final p = line.project(xy(400, 30));
      expect(p.s, closeTo(400, 0.5));
      expect(p.offsetMetres, closeTo(30, 0.1));
      expect(distanceMetres(p.point, xy(400, 0)), lessThan(0.5));

      final q = line.project(xy(970, 600));
      expect(q.s, closeTo(1600, 0.5));
      expect(q.offsetMetres, closeTo(30, 0.1));
    });

    test('clamps a point beyond the start or the end to that end', () {
      final before = line.project(xy(-80, -60));
      expect(before.s, 0);

      expect(before.offsetMetres, closeTo(100, 0.1));
      expect(before.point, line.points.first);

      final after = line.project(xy(1000, 1200));
      expect(after.s, closeTo(line.length, 1e-6));

      expect(after.offsetMetres, closeTo(200, 0.1));
      expect(distanceMetres(after.point, line.points.last), lessThan(1e-6));
    });

    test('drops consecutive duplicate points', () {
      final doubled = lineThrough([(0, 0), (0, 0), (1000, 0), (1000, 0)]);
      expect(doubled.points, hasLength(2));
      expect(doubled.length, closeTo(1000, 0.5));
    });

    test('rejects a line without two distinct points', () {
      expect(() => lineThrough([(0, 0), (0, 0)]), throwsArgumentError);
    });
  });

  group('a line that loops back across itself', () {
    // East 1000 m, north 500 m, west 500 m, then south 1000 m, crossing the
    // first leg at (500, 0): there at s = 500 and again at s = 2500.
    final line = lineThrough([
      (0, 0),
      (1000, 0),
      (1000, 500),
      (500, 500),
      (500, -500),
    ]);
    final crossing = xy(503, 2);

    test('over the whole line the closest pass wins', () {
      // 2 m from the first leg, 3 m from the last.
      expect(line.project(crossing).s, closeTo(503, 1));
    });

    test('a range clamps to its edge when the point lies outside it', () {
      final p = line.projectWithin(crossing, 1300, 1500);
      expect(p.s, closeTo(1300, 0.5));
    });
  });

  group('the grid index on the route 73 shape', () {
    test(
      'answers a bogus fix at (0, 0) promptly',
      () {
        final line = route73Lines()[RouteDirection.outbound]!;
        final p = line.project(const GeoPoint(0, 0));
        expect(p.offsetMetres, greaterThan(5000000));
      },
      timeout: const Timeout(Duration(seconds: 5)),
    );

    for (final direction in RouteDirection.values) {
      test('agrees with a brute-force scan ($direction)', () {
        final line = route73Lines()[direction]!;
        final local = [for (final p in line.points) line.projection.toLocal(p)];
        var minX = double.infinity, maxX = double.negativeInfinity;
        var minY = double.infinity, maxY = double.negativeInfinity;
        for (final v in local) {
          minX = math.min(minX, v.x);
          maxX = math.max(maxX, v.x);
          minY = math.min(minY, v.y);
          maxY = math.max(maxY, v.y);
        }
        final random = math.Random(73 + direction.index);
        for (var i = 0; i < 2000; i++) {
          // Mostly close to the line, some across the whole box and beyond.
          final LocalPoint q;
          if (i.isEven) {
            final v = local[random.nextInt(local.length)];
            q = LocalPoint(
              v.x + (random.nextDouble() - 0.5) * 400,
              v.y + (random.nextDouble() - 0.5) * 400,
            );
          } else {
            q = LocalPoint(
              minX - 3000 + random.nextDouble() * (maxX - minX + 6000),
              minY - 3000 + random.nextDouble() * (maxY - minY + 6000),
            );
          }
          final fix = line.projection.toGeo(q);

          var best = double.infinity;
          var bestS = 0.0;
          for (var s = 0; s < local.length - 1; s++) {
            final t = closestSegmentParameter(local[s], local[s + 1], q);
            final d = distanceSquaredAt(local[s], local[s + 1], t, q);
            if (d < best) {
              best = d;
              final c = line.cumulativeDistances;
              bestS = c[s] + t * (c[s + 1] - c[s]);
            }
          }

          final got = line.project(fix);
          final gotLocal = line.projection.toLocal(got.point);
          expect(
            gotLocal.distanceTo(q),
            closeTo(math.sqrt(best), 1e-6),
            reason: 'offset at $q',
          );
          expect(got.s, closeTo(bestS, 1e-6), reason: 's at $q');
        }
      });
    }
  });
}
