import 'package:bustracker_core/src/matching/line_passes.dart';
import 'package:test/test.dart';

import '../support/plane.dart';

/// Passes whose arc length and offset are each within half a metre of
/// [expected].
Matcher passesAt(List<(double, double)> expected) => pairwiseCompare(
  expected,
  ((double, double) want, LinePass actual) =>
      (actual.s - want.$1).abs() <= 0.5 &&
      (actual.offsetMetres - want.$2).abs() <= 0.5,
  'within 0.5 m of (s, offset)',
);

void main() {
  test('a camera beside a straight road is passed once, where it stands', () {
    final east = lineThrough([(0, 0), (3000, 0)]);
    final west = lineThrough([(3000, 0), (0, 0)]);

    expect(LinePasses(east).near(xy(1200, 12)), passesAt([(1200, 12)]));
    expect(LinePasses(west).near(xy(1200, 12)), passesAt([(1800, 12)]));
  });

  test('a camera further from the road than the limit is not passed', () {
    final road = lineThrough([(0, 0), (3000, 0)]);

    expect(LinePasses(road).near(xy(1200, 60)), isEmpty);
    expect(
      LinePasses(road).near(xy(1200, 60), maxOffsetMetres: 70),
      passesAt([(1200, 60)]),
    );
  });

  test('a camera at a bend is passed once, at the corner', () {
    final bend = lineThrough([(0, 0), (1000, 0), (1000, 1000)]);

    expect(LinePasses(bend).near(xy(1010, -10)), hasLength(1));
    expect(LinePasses(bend).near(xy(1010, -10)).single.s, closeTo(1000, 0.5));
  });

  test('an out-and-back road passes a camera twice, once each way', () {
    final outAndBack = lineThrough([(0, 0), (2000, 0), (2000, 20), (0, 20)]);

    expect(
      LinePasses(outAndBack).near(xy(500, 10)),
      passesAt([(500, 10), (3520, 10)]),
    );
  });

  test('a loop through the same crossing passes a camera there twice', () {
    // East along y = 0, round, and back south through (1000, 0) at
    // s = 3600.
    final loop = lineThrough([
      (0, 0),
      (2000, 0),
      (2000, 300),
      (1000, 300),
      (1000, -300),
    ]);

    expect(
      LinePasses(loop).near(xy(1005, 5)),
      passesAt([(1005, 5), (3595, 5)]),
    );
  });
}
