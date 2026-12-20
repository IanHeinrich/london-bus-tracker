import 'package:bustracker_core/bustracker_core.dart';
import 'package:test/test.dart';

void main() {
  // Expected values were worked out independently of the haversine code: from
  // the 3D chord between the two unit vectors (d = 2R asin(chord / 2)), and
  // for the meridian pair from d = R * dLat in radians.
  const trafalgarSquare = GeoPoint(51.5080, -0.1281);
  const nearWaterloo = GeoPoint(51.5033, -0.1145);

  for (final (name, a, b, metres, tolerance) in [
    (
      'two central London points about 1 km apart',
      trafalgarSquare,
      nearWaterloo,
      1076.63,
      0.5,
    ),
    (
      'a pure north-south step of 0.009 degrees is R * dLat',
      const GeoPoint(51.5, -0.1),
      const GeoPoint(51.509, -0.1),
      1000.756,
      0.5,
    ),
    ('a point to itself', trafalgarSquare, trafalgarSquare, 0.0, 0.0),
  ]) {
    test('$name, either way', () {
      expect(distanceMetres(a, b), closeTo(metres, tolerance));
      expect(distanceMetres(b, a), distanceMetres(a, b));
    });
  }
}
