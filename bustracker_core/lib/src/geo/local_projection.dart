import 'dart:math' as math;

import 'geo_point.dart';

/// A position in a [LocalProjection]'s flat plane, in metres east ([x]) and
/// north ([y]) of the projection's reference point.
class LocalPoint {
  /// Creates a point [x] metres east and [y] metres north of the reference.
  const LocalPoint(this.x, this.y);

  /// Metres east of the reference point.
  final double x;

  /// Metres north of the reference point.
  final double y;

  /// The straight-line distance to [other] in metres.
  double distanceTo(LocalPoint other) {
    final dx = other.x - x;
    final dy = other.y - y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'LocalPoint($x, $y)';
}

/// An equirectangular projection to flat metres around a reference point.
///
/// North-south scale is exact everywhere. East-west scale is exact at
/// [referenceLat] and off by about tan(lat) times the latitude difference in
/// radians elsewhere: roughly 0.02% per kilometre north or south. Centre it
/// on the data ([LocalProjection.around]) and use it for local distances,
/// such as a fix's offset from a nearby segment: a 100 m offset 10 km from
/// the reference latitude is out by about 0.2 m.
///
/// The mapping is affine in latitude and longitude, so a straight segment
/// in the plane is a straight segment in degrees and linear interpolation
/// agrees in both.
class LocalProjection {
  /// Creates a projection centred on [referenceLat] and [referenceLon].
  LocalProjection(this.referenceLat, {this.referenceLon = 0})
    : _metresPerDegreeLon =
          _metresPerDegreeLat * math.cos(referenceLat * math.pi / 180);

  /// Creates a projection centred on the bounding box of [points].
  ///
  /// Throws an [ArgumentError] if [points] is empty.
  factory LocalProjection.around(Iterable<GeoPoint> points) {
    if (points.isEmpty) {
      throw ArgumentError.value(points, 'points', 'must not be empty');
    }
    var minLat = double.infinity;
    var maxLat = double.negativeInfinity;
    var minLon = double.infinity;
    var maxLon = double.negativeInfinity;
    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLon = math.min(minLon, p.lon);
      maxLon = math.max(maxLon, p.lon);
    }
    return LocalProjection(
      (minLat + maxLat) / 2,
      referenceLon: (minLon + maxLon) / 2,
    );
  }

  static const double _metresPerDegreeLat = earthRadiusMetres * math.pi / 180;

  final double _metresPerDegreeLon;

  /// The latitude, in degrees, at which east-west scale is exact.
  final double referenceLat;

  /// The longitude, in degrees, that maps to x = 0.
  final double referenceLon;

  /// Projects [p] into the plane.
  LocalPoint toLocal(GeoPoint p) => LocalPoint(
    (p.lon - referenceLon) * _metresPerDegreeLon,
    (p.lat - referenceLat) * _metresPerDegreeLat,
  );

  /// Maps a plane point [p] back to latitude and longitude.
  GeoPoint toGeo(LocalPoint p) => GeoPoint(
    referenceLat + p.y / _metresPerDegreeLat,
    referenceLon + p.x / _metresPerDegreeLon,
  );
}
