import 'package:bustracker_core/bustracker_core.dart' show GeoPoint, RouteLine;

/// The line through [points], flattened `[lat, lon, ...]` as
/// `RouteShape.points` stores them; null when it has fewer than two
/// distinct points or cannot be built at all.
RouteLine? routeLineOrNull(List<double> points) {
  try {
    return RouteLine([
      for (var i = 0; i + 1 < points.length; i += 2)
        GeoPoint(points[i], points[i + 1]),
    ]);
  } catch (_) {
    // Any Object: one shape that breaks the geometry must cost only its own
    // line (unmatched, no stop positions, no cameras), not every poll, stop
    // lookup or camera index build that reads it.
    return null;
  }
}
