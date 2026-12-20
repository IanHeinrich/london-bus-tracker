import 'dart:math' as math;

/// Mean Earth radius in metres (IUGG), used for all great-circle distances.
const double earthRadiusMetres = 6371008.8;

/// An immutable WGS84 position in decimal degrees.
///
/// Named `GeoPoint` rather than `LatLng` so it never clashes with
/// `package:latlong2` in the app.
class GeoPoint {
  /// Creates a point at [lat] degrees north and [lon] degrees east.
  const GeoPoint(this.lat, this.lon);

  /// Latitude in degrees, positive north.
  final double lat;

  /// Longitude in degrees, positive east.
  final double lon;

  @override
  bool operator ==(Object other) =>
      other is GeoPoint && other.lat == lat && other.lon == lon;

  @override
  int get hashCode => Object.hash(lat, lon);

  @override
  String toString() => 'GeoPoint($lat, $lon)';
}

/// The great-circle distance between [a] and [b] in metres (haversine).
double distanceMetres(GeoPoint a, GeoPoint b) {
  final lat1 = _radians(a.lat);
  final lat2 = _radians(b.lat);
  final dLat = lat2 - lat1;
  final dLon = _radians(b.lon - a.lon);
  final sinHalfLat = math.sin(dLat / 2);
  final sinHalfLon = math.sin(dLon / 2);
  final h =
      sinHalfLat * sinHalfLat +
      math.cos(lat1) * math.cos(lat2) * sinHalfLon * sinHalfLon;
  return 2 * earthRadiusMetres * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
}

/// The heading from [a] to [b] in degrees clockwise from north, in
/// [0, 360), with east-west scaled at their mid latitude: a flat-earth
/// bearing, close enough over the length of a route segment.
double bearingDegrees(GeoPoint a, GeoPoint b) {
  final east = (b.lon - a.lon) * math.cos(_radians((a.lat + b.lat) / 2));
  final north = b.lat - a.lat;
  final degrees = math.atan2(east, north) * 180 / math.pi;
  return degrees < 0 ? degrees + 360 : degrees;
}

double _radians(double degrees) => degrees * math.pi / 180;
