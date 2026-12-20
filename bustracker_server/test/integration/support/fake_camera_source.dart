import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_camera_parsing.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';

/// One `/Place/Type/JamCam` entry as TfL sends it, for camera
/// `JamCams_<cameraId>`. [imageUrl] defaults to the camera's still on the
/// JamCam bucket.
Map<String, Object?> jamCamEntry(
  String cameraId, {
  required double lat,
  required double lon,
  String? name,
  bool available = true,
  String? view = 'East Facing (Home)',
  String? imageUrl,
}) => {
  r'$type':
      'Tfl.Api.Presentation.Entities.Place, Tfl.Api.Presentation.Entities',
  'id': 'JamCams_$cameraId',
  'url': '/Place/JamCams_$cameraId',
  'commonName': name ?? 'Camera $cameraId',
  'placeType': 'JamCam',
  'additionalProperties': [
    _property('payload', 'available', '$available'),
    _property(
      'payload',
      'imageUrl',
      imageUrl ??
          'https://s3-eu-west-1.amazonaws.com/jamcams.tfl.gov.uk/$cameraId.jpg',
    ),
    _property(
      'payload',
      'videoUrl',
      'https://s3-eu-west-1.amazonaws.com/jamcams.tfl.gov.uk/$cameraId.mp4',
    ),
    if (view != null) _property('cameraView', 'view', view),
  ],
  'children': const [],
  'childrenUrls': const [],
  'lat': lat,
  'lon': lon,
};

Map<String, Object?> _property(String category, String key, String value) => {
  'category': category,
  'key': key,
  'sourceSystemKey': 'JamCams',
  'value': value,
  'modified': '2026-12-02T14:35:21.317Z',
};

/// A [CameraSource] that answers with the entries a test hands it, read by
/// the real parser, with no network.
class FakeCameraSource implements CameraSource {
  /// The response body, as TfL would send it.
  final List<Map<String, Object?>> entries = [];

  /// When set, every request fails as TfL being down would.
  bool failing = false;

  /// How many times the list was asked for.
  int requests = 0;

  @override
  Future<List<ListedCamera>> cameras() async {
    requests++;
    if (failing) {
      throw TflRequestException(
        'HTTP 503',
        url: Uri.parse('https://api.tfl.gov.uk/Place/Type/JamCam'),
        statusCode: 503,
      );
    }
    return parseCameras([...entries]);
  }
}
