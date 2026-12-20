import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/matching/stop_arc_lengths.dart';
import 'package:test/test.dart';

import '../support/plane.dart';

List<GeoPoint> stopsAt(List<(double, double)> points) => [
  for (final (x, y) in points) xy(x, y),
];

/// [expected] with each number as within half a metre.
Matcher arcLengths(List<double?> expected) => pairwiseCompare(
  expected,
  (Object? actual, Object? want) => want == null
      ? actual == null
      : actual is double && (actual - (want as double)).abs() <= 0.5,
  'within 0.5 m of',
);

void main() {
  test('stops along a straight road land where they stand', () {
    final road = lineThrough([(0, 0), (3000, 0)]);

    expect(
      stopArcLengths(road, stopsAt([(0, 6), (400, -8), (1750, 5), (3000, 7)])),
      arcLengths([0, 400, 1750, 3000]),
    );
  });

  test('no stops give no arc lengths', () {
    expect(stopArcLengths(lineThrough([(0, 0), (100, 0)]), const []), isEmpty);
  });

  group('a line that crosses itself', () {
    // East along y = 0 to x = 2000, north, west along y = 300, then south
    // along x = 1000, crossing the first leg at (1000, 0), and east along
    // y = -300 to x = 3000. The crossing is at s = 1000 on the first pass
    // and s = 3600 on the second.
    final loop = lineThrough([
      (0, 0),
      (2000, 0),
      (2000, 300),
      (1000, 300),
      (1000, -300),
      (3000, -300),
    ]);

    test(
      'a stop at the crossing takes the pass its calling order puts it on',
      () {
        // The stop at the crossing is 5 m from the first pass and 0 m from
        // the second, but is called before the loop.
        expect(
          stopArcLengths(
            loop,
            stopsAt([
              (500, 5),
              (1000, 5),
              (2000, 150),
              (1500, 305),
              (1000, 2),
              (995, -100),
              (2500, -295),
            ]),
          ),
          arcLengths([500, 1000, 2150, 2800, 3598, 3700, 5400]),
        );
      },
    );

    test('a stop listed out of order is left out rather than skipping the '
        'stops after it', () {
      // (1000, -250) is only near the second pass, after the loop's stops.
      expect(
        stopArcLengths(
          loop,
          stopsAt([(500, 5), (1000, -250), (2000, 150), (1500, 305)]),
        ),
        arcLengths([500, null, 2150, 2800]),
      );
    });
  });

  test('on an out-and-back along one road, stops on the way back land on '
      'the way back even where the way out is nearer', () {
    // Out east along y = 0, turn, back west along y = 8.
    final outAndBack = lineThrough([(0, 0), (1000, 0), (1000, 8), (0, 8)]);

    expect(
      stopArcLengths(
        outAndBack,
        // The last stop is 3 m from the way out and 5 m from the way back.
        stopsAt([(300, -6), (800, -6), (800, 14), (300, 3)]),
      ),
      arcLengths([300, 800, 1208, 1708]),
    );
  });

  group('a stop off the line', () {
    final road = lineThrough([(0, 0), (3000, 0)]);

    test('is null and its neighbours still land', () {
      expect(
        stopArcLengths(road, stopsAt([(500, 5), (1000, 200), (1500, -5)])),
        arcLengths([500, null, 1500]),
      );
    });

    test('within maxOffsetMetres is placed', () {
      expect(
        stopArcLengths(
          road,
          stopsAt([(500, 5), (1000, 200), (1500, -5)]),
          maxOffsetMetres: 250,
        ),
        arcLengths([500, 1000, 1500]),
      );
    });
  });

  test('a stop a little behind the one before it is given that stop\'s '
      'arc length, so the result never decreases', () {
    final road = lineThrough([(0, 0), (3000, 0)]);

    expect(
      stopArcLengths(road, stopsAt([(500, 5), (504, -6), (497, 6)])),
      arcLengths([500, 504, 504]),
    );
  });
}
