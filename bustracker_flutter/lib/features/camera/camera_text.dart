import 'package:bustracker_core/bustracker_core.dart' show tidyCameraText;
import 'package:bustracker_flutter/ui/common/distance_text.dart';

export 'package:bustracker_core/bustracker_core.dart'
    show CameraFacing, CameraView, readCameraView, tidyCameraText;

/// Where the camera images come from, said wherever a still shows.
const cameraSourceText = 'Camera images from TfL';

/// A camera's name as the app titles it: "Oxford St / Orchard St".
String tidyCameraName(String name) {
  final tidy = tidyCameraText(name);
  return tidy.isEmpty ? 'Traffic camera' : tidy;
}

/// A stop's name as a "where" line names it: the part before any " / ",
/// with runs of spaces made one ("Waterloo Station").
String shortStopName(String name) {
  final one = name.replaceAll(RegExp(r'\s+'), ' ').trim();
  final cut = one.indexOf(' / ');
  return cut < 0 ? one : one.substring(0, cut).trim();
}

/// The title of a stuck bus's camera, from its signed distance [metres]
/// along the route (negative when behind the bus): "Camera 80 m behind",
/// "Camera 120 m ahead".
String stuckCameraTitle(double metres) => metres < 0
    ? 'Camera ${cameraDistanceText(-metres)} behind'
    : 'Camera ${cameraDistanceText(metres)} ahead';
