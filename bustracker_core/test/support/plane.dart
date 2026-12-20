import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/local_projection.dart';
import 'package:bustracker_core/src/geo/route_line.dart';

/// A flat plane in central London, so test geometry can be written in
/// metres.
final LocalProjection plane = LocalProjection(51.52, referenceLon: -0.1);

/// The point [x] metres east and [y] metres north of the plane's centre.
GeoPoint xy(double x, double y) => plane.toGeo(LocalPoint(x, y));

/// A line through [points], given as metres east and north.
RouteLine lineThrough(List<(double, double)> points) =>
    RouteLine([for (final (x, y) in points) xy(x, y)], projection: plane);
