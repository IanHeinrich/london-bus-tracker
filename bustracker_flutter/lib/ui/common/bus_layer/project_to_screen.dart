import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Projects [position] to the map's screen space under [camera].
Offset projectToScreen(MapCamera camera, LatLng position) {
  if (camera.rotation != 0) return camera.latLngToScreenOffset(position);
  final origin =
      camera.projectAtZoom(camera.center) -
      camera.nonRotatedSize.center(Offset.zero);
  return camera.projectAtZoom(position) - origin;
}
