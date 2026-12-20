import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;

/// One traffic camera as TfL's camera list gives it.
class ListedCamera {
  const ListedCamera({
    required this.cameraId,
    required this.name,
    required this.position,
    required this.available,
    this.view,
    this.imageUrl,
    this.videoUrl,
  });

  /// TfL's id without its `JamCams_` prefix, e.g. `00001.07450`.
  final String cameraId;

  final String name;

  final GeoPoint position;

  /// Whether TfL lists the camera as working and its still is on the
  /// JamCam bucket.
  final bool available;

  /// Which way the camera faces, as TfL's free text, when it gives any.
  final String? view;

  /// The still, only ever on the JamCam bucket ([isJamCamAsset]).
  final Uri? imageUrl;

  /// The clip, only ever on the JamCam bucket ([isJamCamAsset]).
  final Uri? videoUrl;
}

/// The list of TfL's traffic cameras.
abstract interface class CameraSource {
  /// Every camera TfL lists, available or not.
  ///
  /// Throws when the list cannot be read.
  Future<List<ListedCamera>> cameras();
}

/// The host TfL's JamCam stills and clips are served from.
const String jamCamHost = 's3-eu-west-1.amazonaws.com';

/// The path every JamCam still and clip starts with.
const String jamCamPathPrefix = '/jamcams.tfl.gov.uk/';

/// Whether [url] is a file on TfL's JamCam bucket: HTTPS, on [jamCamHost],
/// under [jamCamPathPrefix]. Nothing else is stored, so the feed can never
/// point the server anywhere else.
bool isJamCamAsset(Uri url) =>
    url.scheme == 'https' &&
    url.host == jamCamHost &&
    !url.hasPort &&
    url.userInfo.isEmpty &&
    url.path.startsWith(jamCamPathPrefix) &&
    !url.pathSegments.contains('..') &&
    !url.hasQuery &&
    !url.hasFragment;
