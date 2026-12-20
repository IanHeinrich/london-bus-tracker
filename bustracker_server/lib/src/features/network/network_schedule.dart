import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/common/recurring_schedule.dart';
import 'package:bustracker_server/src/generated/future_calls.dart';
import 'package:serverpod/serverpod.dart';

import 'network_refresh_future_call.dart';

/// The identifier the nightly entry is stored under, so a boot can find it.
const String networkRefreshCallId = 'network-refresh-nightly';

/// When the refresh runs, every day, in UTC. A full refresh takes about
/// five minutes at the client's pacing.
const String networkRefreshCron = '30 2 * * *';

/// Makes sure exactly one nightly network refresh is scheduled, then runs one
/// straight away if the network looks incomplete (no shapes, or a line with
/// none), so a fresh database or a refresh cut short does not wait for the
/// night. The immediate run is skipped in the test run mode.
Future<void> ensureNetworkSchedule(Serverpod pod) async {
  await ensureRecurringSchedule(
    pod,
    identifier: networkRefreshCallId,
    cron: networkRefreshCron,
    schedule: () => pod.futureCalls
        .callRecurring(identifier: networkRefreshCallId)
        .cron(networkRefreshCron)
        .networkRefresh
        .run(),
  );
  refreshAtBootIf(
    pod,
    name: 'Network refresh',
    needed: (session) async {
      final result = await session.db.unsafeQuery(_linesWithoutShapeQuery);
      return (result.first.first as int) != 0;
    },
    refresh: runNetworkRefresh,
  );
}

/// Lines with no stored shape, or -1 meaning "no shapes at all".
const String _linesWithoutShapeQuery = '''
SELECT CASE WHEN NOT EXISTS (SELECT 1 FROM route_shape) THEN -1
  ELSE (SELECT COUNT(*) FROM bus_line l WHERE NOT EXISTS
    (SELECT 1 FROM route_shape s WHERE s."lineId" = l."lineId")) END
''';
