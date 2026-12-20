import 'dart:math' as math;

import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, LinePasses, facingAngleToRoute, readCameraView;
import 'package:bustracker_server/src/features/network/route_shape_line.dart';
import 'package:bustracker_server/src/generated/protocol.dart';

/// Matches cameras to route shapes: a camera lies on a route at each pass
/// of the route's line within [matchMetres] of it where it looks along the
/// route's road, not down a side road it stands beside.
///
/// A camera whose `view` text names a facing ([readCameraView]) is kept at
/// a pass when the facing is within [maxFacingAngle] of the route's way
/// there, either way along it ([facingAngleToRoute]: the 40 m arriving, the
/// 40 m leaving, or the segment at the pass). One whose text names none is
/// kept only within [unknownFacingMetres] of the line.
///
/// Built once over the cameras, then asked about each shape: only cameras
/// inside the shape's bounding box, widened by [boxMarginMetres], are
/// looked at closely.
class CameraMatcher {
  CameraMatcher(Iterable<TrafficCamera> cameras)
    : _cameras = [
        for (final c in cameras)
          (
            c.cameraId,
            GeoPoint(c.lat, c.lon),
            readCameraView(c.view).facing?.bearing,
          ),
      ];

  /// How close a route's line must pass a camera for the camera to be on
  /// the route. Tuned on route 73.
  static const double matchMetres = 40;

  /// The widest angle, in degrees, between a camera's facing and the
  /// route's way at a pass for the camera to count as looking along the
  /// route. Not 45: TfL names only eight facings and often calls a road at
  /// 135 degrees "SOUTH". Measured on every stored route shape against the
  /// available cameras.
  static const double maxFacingAngle = 60;

  /// How close a route's line must pass a camera whose `view` text names no
  /// facing ("Home", a place name): with no facing to check, only a camera
  /// close enough to stand on the route's own road is kept.
  static const double unknownFacingMetres = 25;

  /// How far outside a shape's bounding box cameras are still looked at.
  static const double boxMarginMetres = 50;

  final List<(String, GeoPoint, double?)> _cameras;

  /// The passes of the line through [points] (flattened as
  /// `[lat, lon, ...]`, as in `RouteShape.points`) where each camera looks
  /// along it, in order along the line; none for a line with fewer than two
  /// distinct points.
  List<RouteCamera> along(List<double> points) {
    if (_cameras.isEmpty) return const [];
    final line = routeLineOrNull(points);
    if (line == null) return const [];
    var minLat = double.infinity, maxLat = double.negativeInfinity;
    var minLon = double.infinity, maxLon = double.negativeInfinity;
    for (var i = 0; i + 1 < points.length; i += 2) {
      minLat = math.min(minLat, points[i]);
      maxLat = math.max(maxLat, points[i]);
      minLon = math.min(minLon, points[i + 1]);
      maxLon = math.max(maxLon, points[i + 1]);
    }
    const metresPerDegree = 111320.0;
    final latMargin = boxMarginMetres / metresPerDegree;
    final widest = math.max(minLat.abs(), maxLat.abs()) * math.pi / 180;
    final lonMargin =
        boxMarginMetres / (metresPerDegree * math.max(math.cos(widest), 0.01));

    LinePasses? passes;
    final found = <RouteCamera>[];
    for (final (cameraId, position, facing) in _cameras) {
      if (position.lat < minLat - latMargin ||
          position.lat > maxLat + latMargin ||
          position.lon < minLon - lonMargin ||
          position.lon > maxLon + lonMargin) {
        continue;
      }
      // The nearest point of the whole line, from its spatial index: if
      // that is too far, no pass can be near.
      if (line.project(position).offsetMetres > matchMetres) continue;
      passes ??= LinePasses(line);
      for (final pass in passes.near(position, maxOffsetMetres: matchMetres)) {
        if (facing == null
            ? pass.offsetMetres > unknownFacingMetres
            : facingAngleToRoute(line, pass.s, facing) > maxFacingAngle) {
          continue;
        }
        found.add(
          RouteCamera(
            cameraId: cameraId,
            s: pass.s,
            offsetMetres: pass.offsetMetres,
          ),
        );
      }
    }
    found.sort((a, b) {
      final byS = a.s.compareTo(b.s);
      return byS != 0 ? byS : a.cameraId.compareTo(b.cameraId);
    });
    return List.unmodifiable(found);
  }
}
