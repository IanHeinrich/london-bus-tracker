import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bustracker_core/src/drawing/offset_polyline.dart';
import 'package:test/test.dart';

Float64List xys(List<double> values) => Float64List.fromList(values);

/// What [offsetPolylineInto] writes, in a list of just its points.
Float64List offsetPolyline(
  Float64List xy,
  double distance, {
  double miterLimit = defaultMiterLimit,
}) {
  final out = Float64List(offsetPolylineCapacity(xy.length >> 1));
  final count = offsetPolylineInto(xy, distance, out, miterLimit: miterLimit);
  return Float64List.sublistView(out, 0, count * 2);
}

/// [expected] as interleaved x and y, each within 1e-9.
Matcher points(List<double> expected) => pairwiseCompare(
  expected,
  (double want, Object? actual) =>
      actual is double && (actual - want).abs() <= 1e-9,
  'within 1e-9 of',
);

void main() {
  group('strandOffset', () {
    test('centres the strands on the road', () {
      expect([for (var i = 0; i < 3; i++) strandOffset(i, 3, 4)], [-4, 0, 4]);
      expect([for (var i = 0; i < 2; i++) strandOffset(i, 2, 4)], [-2, 2]);
      expect(strandOffset(0, 1, 4), 0);
    });
  });

  group('an offset polyline', () {
    test('a positive distance is to the left of travel with y down', () {
      // Travelling east, left on screen is up: negative y.
      expect(offsetPolyline(xys([0, 0, 10, 0]), 2), points([0, -2, 10, -2]));
      // Travelling down the screen, left is east.
      expect(offsetPolyline(xys([0, 0, 0, 10]), 2), points([2, 0, 2, 10]));
      expect(offsetPolyline(xys([0, 0, 10, 0]), -2), points([0, 2, 10, 2]));
    });

    test('a right angle gets a miter on both sides', () {
      // East, then down the screen: a right turn, so the left is outside.
      final corner = xys([0, 0, 10, 0, 10, 10]);
      expect(offsetPolyline(corner, 1), points([0, -1, 11, -1, 11, 10]));
      expect(offsetPolyline(corner, -1), points([0, 1, 9, 1, 9, 10]));
    });

    test('a straight run through a vertex keeps it in line', () {
      expect(
        offsetPolyline(xys([0, 0, 5, 0, 10, 0]), 1),
        points([0, -1, 5, -1, 10, -1]),
      );
    });

    test('a turn sharper than the miter limit is bevelled', () {
      // East, then back nearly the way it came.
      final hairpin = xys([0, 0, 100, 0, 0, 10]);
      final out = offsetPolyline(hairpin, 3);
      expect(out.length, 8, reason: 'two points at the corner');
      // Every point stays within distance * miterLimit of the corner.
      for (var k = 2; k < 6; k += 2) {
        final dx = out[k] - 100;
        final dy = out[k + 1];
        expect(
          math.sqrt(dx * dx + dy * dy),
          lessThanOrEqualTo(3 * defaultMiterLimit + 1e-9),
        );
      }
      expect(out.sublist(2, 4), points([100, -3]));
    });

    test('a turn within the limit is not bevelled', () {
      // A 90 degree turn has a miter of sqrt 2; a limit of 1.5 keeps it.
      final corner = xys([0, 0, 10, 0, 10, 10]);
      expect(offsetPolyline(corner, 1, miterLimit: 1.5).length, 6);
      expect(offsetPolyline(corner, 1, miterLimit: 1.2).length, 8);
    });

    test('a U-turn bevels rather than dividing by zero', () {
      final out = offsetPolyline(xys([0, 0, 10, 0, 0, 0]), 1);
      expect(out, points([0, -1, 10, -1, 10, 1, 0, 1]));
    });

    test('zero-length segments are skipped', () {
      expect(
        offsetPolyline(xys([0, 0, 0, 0, 10, 0, 10, 0, 10, 0]), 1),
        points([0, -1, 10, -1]),
      );
      expect(
        offsetPolyline(xys([0, 0, 10, 0, 10, 1e-9, 10, 10]), 1),
        points([0, -1, 11, -1, 11, 10]),
      );
    });

    test('a polyline with no length gives no points', () {
      expect(offsetPolyline(xys([]), 1), isEmpty);
      expect(offsetPolyline(xys([3, 4]), 1), isEmpty);
      expect(offsetPolyline(xys([3, 4, 3, 4]), 1), isEmpty);
    });

    test('bad arguments are errors', () {
      expect(() => offsetPolyline(xys([0, 0, 1]), 1), throwsArgumentError);
      expect(
        () => offsetPolyline(xys([0, 0, 1, 0]), 1, miterLimit: 0.5),
        throwsArgumentError,
      );
    });
  });

  group('the output buffer', () {
    test('can be reused, the point count saying how much is filled', () {
      final road = xys([0, 0, 10, 0, 10, 10, 0, 10]);
      final out = Float64List(offsetPolylineCapacity(4));
      expect(out.length, 12);
      expect(offsetPolylineInto(road, 1, out), 4);
      expect(out.sublist(0, 8), points([0, -1, 11, -1, 11, 11, 0, 11]));
      expect(offsetPolylineInto(road, -1, out), 4);
      expect(out.sublist(0, 8), points([0, 1, 9, 1, 9, 9, 0, 9]));
    });

    test('at its capacity holds a bevel at every interior vertex', () {
      // A zigzag of hairpins: every interior vertex bevels.
      final zigzag = xys([0, 0, 10, 0, 0, 1, 10, 2, 0, 3]);
      final out = Float64List(offsetPolylineCapacity(5));
      expect(offsetPolylineInto(zigzag, 1, out), 8);
    });

    test('shorter than the capacity is an error', () {
      expect(
        () => offsetPolylineInto(xys([0, 0, 1, 0, 1, 1]), 1, Float64List(6)),
        throwsArgumentError,
      );
    });
  });
}
