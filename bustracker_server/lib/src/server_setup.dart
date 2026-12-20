import 'package:bustracker_server/src/features/cameras/camera_image_route.dart';
import 'package:bustracker_server/src/features/cameras/camera_schedule.dart';
import 'package:bustracker_server/src/features/health/health_watcher.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/features/network/network_schedule.dart';
import 'package:serverpod/serverpod.dart';

/// Wires the server and starts it. `server.dart` only creates the pod and
/// calls this.
Future<void> startServer(Serverpod pod) async {
  installCameraRoutes(pod);
  await pod.start();
  await ensureNetworkSchedule(pod);
  await ensureCameraSchedule(pod);
  final poller = startLivePoller(pod);
  final healthChecks = startHealthWatcher(pod);
  // Serverpod's own SIGTERM and SIGINT handling runs these after the API
  // stops taking requests and before the database pool closes, so the
  // poller can still release its lease and the next container polls at
  // once rather than after the lease lapses. The API is marked experimental,
  // but Serverpod is pinned exactly.
  pod.experimental.shutdownTasks
    ..addTask('Live poller', poller.stop)
    ..addTask('Health watcher', healthChecks.stop);
}
