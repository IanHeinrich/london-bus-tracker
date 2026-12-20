import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/feeds/tfl/camera_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_camera_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_shared_client.dart';
import 'package:serverpod/serverpod.dart';

import 'camera_refresher.dart';

/// The hourly schedule around [runCameraRefresh]. Scheduled at boot by
/// `ensureCameraSchedule` in `camera_schedule.dart`.
class CameraRefreshFutureCall extends FutureCall {
  Future<void> run(Session session) => runCameraRefresh(session);
}

/// Refreshes the camera list from TfL, logging the outcome. Never throws.
///
/// One TfL request, through the process's shared TfL client, once the TfL
/// budget allows ([runBudgetedRefresh]). Joins a refresh already running
/// rather than starting a second. Tests pass their own [source] and
/// [budget].
Future<void> runCameraRefresh(
  Session session, {
  CameraSource? source,
  TflBudget? budget,
  Duration deadline = Limits.cameraRefreshDeadline,
}) => runBudgetedRefresh(
  session,
  name: 'Camera refresh',
  budget: budget,
  deadline: deadline,
  refresh: (budgeted) async {
    final report = await CameraRefresher(
      _BudgetedCameraSource(
        source ?? TflCameraSource(sharedTflClient(session)),
        budgeted,
      ),
    ).refresh(session);
    return report.toLogPayload();
  },
);

class _BudgetedCameraSource implements CameraSource {
  const _BudgetedCameraSource(this._source, this._budgeted);

  final CameraSource _source;
  final BudgetedRequests _budgeted;

  @override
  Future<List<ListedCamera>> cameras() => _budgeted(_source.cameras);
}
