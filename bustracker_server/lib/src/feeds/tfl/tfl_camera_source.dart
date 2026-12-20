import 'camera_source.dart';
import 'tfl_camera_parsing.dart';
import 'tfl_client.dart';

/// [CameraSource] over the TfL Unified API: one request for the whole list
/// (about 1.1 MB).
class TflCameraSource implements CameraSource {
  const TflCameraSource(this._client);

  final TflClient _client;

  @override
  Future<List<ListedCamera>> cameras() async =>
      parseCameras(await _client.getJson(const ['Place', 'Type', 'JamCam']));
}
