import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/network/ids.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'camera_index.dart';

/// TfL's traffic cameras: the whole list, and those along a route.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Both count against [Limits.networkData], like
/// the rest of the static network. Neither reaches TfL: the list is
/// refreshed hourly in the background.
class CamerasEndpoint extends Endpoint {
  /// Every available camera, and where clips are fetched from.
  ///
  /// Null when [knownVersion] matches the current version, so the app keeps
  /// its cached copy.
  Future<CameraList?> all(Session session, {String? knownVersion}) async {
    ClientLimits.shared.admitNetworkData(session);
    final index = await CameraIndex.shared.current(session);
    if (index.version == knownVersion) return null;
    return CameraList(
      version: index.version,
      cameras: index.cameras,
      clipsBaseUrl: index.clipsBaseUrl,
    );
  }

  /// The available cameras beside the route of [lineId] (e.g. `73` or
  /// `N73`) in [direction], in order along its route shape, each at every
  /// pass. Null when no shape is stored for that line and direction.
  Future<RouteCameras?> alongRoute(
    Session session,
    String lineId,
    RouteDirection direction,
  ) async {
    ClientLimits.shared.admitNetworkData(session);
    final index = await CameraIndex.shared.current(session);
    final match = index.along(normaliseLineId(lineId), direction);
    if (match == null) return null;
    return RouteCameras(
      routeVersion: match.routeVersion,
      cameraVersion: index.version,
      cameras: match.cameras,
    );
  }
}
