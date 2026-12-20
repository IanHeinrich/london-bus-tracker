import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/feeds/non_empty.dart';

import 'camera_source.dart';

/// The prefix TfL puts on every camera's place id.
const String _idPrefix = 'JamCams_';

/// A camera id once [_idPrefix] is off, e.g. `00001.07450`.
final RegExp cameraIdPattern = RegExp(r'^\d{5}\.\d{5}$');

/// The cameras in a `/Place/Type/JamCam` response.
///
/// An entry without a camera id of the expected form, a name or a valid
/// position is left out. A camera whose still is not on the JamCam bucket
/// ([isJamCamAsset]) is kept as unavailable, without it; a clip elsewhere
/// is dropped.
///
/// Throws [FormatException] when the body is not a list.
List<ListedCamera> parseCameras(Object? json) {
  if (json is! List) {
    throw const FormatException('Camera list is not a list');
  }
  return [
    for (final entry in json)
      if (entry is Map) ?_camera(entry),
  ];
}

ListedCamera? _camera(Map entry) {
  final id = entry['id'];
  if (id is! String || !id.startsWith(_idPrefix)) return null;
  final cameraId = id.substring(_idPrefix.length);
  if (!cameraIdPattern.hasMatch(cameraId)) return null;
  final name = nonEmpty(entry['commonName']);
  if (name == null) return null;
  final position = _point(entry['lat'], entry['lon']);
  if (position == null) return null;

  final properties = <String, String>{};
  final additional = entry['additionalProperties'];
  if (additional is List) {
    for (final property in additional) {
      if (property is! Map) continue;
      final key = property['key'];
      final value = property['value'];
      if (key is String && value is String) properties[key] = value;
    }
  }
  final imageUrl = _jamCamUrl(properties['imageUrl']);
  return ListedCamera(
    cameraId: cameraId,
    name: name,
    position: position,
    available:
        properties['available']?.trim().toLowerCase() == 'true' &&
        imageUrl != null,
    view: nonEmpty(properties['view']),
    imageUrl: imageUrl,
    videoUrl: _jamCamUrl(properties['videoUrl']),
  );
}

Uri? _jamCamUrl(String? value) {
  if (value == null) return null;
  final url = Uri.tryParse(value.trim());
  return url != null && isJamCamAsset(url) ? url : null;
}

GeoPoint? _point(Object? lat, Object? lon) {
  if (lat is! num || lon is! num) return null;
  final la = lat.toDouble();
  final lo = lon.toDouble();
  if (!la.isFinite || !lo.isFinite || la.abs() > 90 || lo.abs() > 180) {
    return null;
  }
  return GeoPoint(la, lo);
}
