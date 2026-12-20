import 'package:bustracker_client/bustracker_client.dart';

/// The cameras endpoint of the fake server: the camera list is [cameras]
/// at [version], with [clipsBaseUrl] (null for clips off), and each
/// route's cameras are [routes] by (lower-case line id, direction). Every
/// request is recorded, and [error] fails both calls while set.
class FakeCamerasEndpoint extends EndpointCameras {
  FakeCamerasEndpoint(super.caller);

  /// The working cameras.
  final cameras = <TrafficCamera>[];

  String version = 'cameras-v1';

  /// Where clips are served from, or null for clips off.
  String? clipsBaseUrl;

  /// Each route's cameras, by (lower-case line id, direction).
  final routes = <(String, RouteDirection), List<RouteCamera>>{};

  /// The shape version each route's cameras are measured along.
  String routeVersion = 'v1';

  /// Thrown by every call while set.
  Object? error;

  /// Every `all` request's known version, in order.
  final listRequests = <String?>[];

  /// Every `alongRoute` request, in order.
  final routeRequests = <(String, RouteDirection)>[];

  /// Adds a working camera.
  TrafficCamera addCamera(
    String cameraId,
    String name, {
    required double lat,
    required double lon,
    String? view,
  }) {
    final camera = TrafficCamera(
      cameraId: cameraId,
      name: name,
      view: view,
      lat: lat,
      lon: lon,
      available: true,
      updatedAt: DateTime.utc(2026, 12, 6),
    );
    cameras.add(camera);
    return camera;
  }

  @override
  Future<CameraList?> all({String? knownVersion}) async {
    listRequests.add(knownVersion);
    final failure = error;
    if (failure != null) throw failure;
    if (knownVersion == version) return null;
    return CameraList(
      version: version,
      cameras: List.of(cameras),
      clipsBaseUrl: clipsBaseUrl,
    );
  }

  @override
  Future<RouteCameras?> alongRoute(
    String lineId,
    RouteDirection direction,
  ) async {
    final key = (lineId.toLowerCase(), direction);
    routeRequests.add(key);
    final failure = error;
    if (failure != null) throw failure;
    final along = routes[key];
    if (along == null) return null;
    return RouteCameras(
      routeVersion: routeVersion,
      cameraVersion: version,
      cameras: List.of(along),
    );
  }
}
