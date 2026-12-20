import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/common/recurring_schedule.dart';
import 'package:bustracker_server/src/generated/future_calls.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'camera_refresh_future_call.dart';

/// The identifier the hourly entry is stored under, so a boot can find it.
const String cameraRefreshCallId = 'camera-refresh-hourly';

/// When the camera refresh runs: every hour at seven minutes past, in UTC.
/// One TfL request each time, 24 a day.
const String cameraRefreshCron = '7 * * * *';

/// Makes sure exactly one hourly camera refresh is scheduled, then runs one
/// straight away if no camera is stored, so a fresh database does not wait
/// for the hour. The immediate run is skipped in the test run mode.
Future<void> ensureCameraSchedule(Serverpod pod) async {
  await ensureRecurringSchedule(
    pod,
    identifier: cameraRefreshCallId,
    cron: cameraRefreshCron,
    schedule: () => pod.futureCalls
        .callRecurring(identifier: cameraRefreshCallId)
        .cron(cameraRefreshCron)
        .cameraRefresh
        .run(),
  );
  refreshAtBootIf(
    pod,
    name: 'Camera refresh',
    needed: (session) async => await TrafficCamera.db.count(session) == 0,
    refresh: runCameraRefresh,
  );
}
