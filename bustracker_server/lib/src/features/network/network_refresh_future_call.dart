import 'package:bustracker_server/src/common/background_refresh.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_shared_client.dart';
import 'package:serverpod/serverpod.dart';

import 'network_refresher.dart';

/// The nightly schedule around [runNetworkRefresh]. Scheduled at boot by
/// `ensureNetworkSchedule` in `network_schedule.dart`.
class NetworkRefreshFutureCall extends FutureCall {
  Future<void> run(Session session) => runNetworkRefresh(session);
}

/// Refreshes the network from TfL, logging the outcome. Never throws.
///
/// Uses the process's shared TfL client, so pacing holds across callers,
/// and waits for the TfL budget before each request
/// ([runBudgetedRefresh]). Joins a refresh already running rather than
/// starting a second. Tests pass their own [source] and [budget].
Future<void> runNetworkRefresh(
  Session session, {
  NetworkSource? source,
  TflBudget? budget,
  Duration deadline = Limits.networkRefreshDeadline,
}) => runBudgetedRefresh(
  session,
  name: 'Network refresh',
  budget: budget,
  deadline: deadline,
  refresh: (budgeted) async {
    final report = await NetworkRefresher(
      _BudgetedNetworkSource(
        source ?? TflNetworkSource(sharedTflClient(session)),
        budgeted,
      ),
    ).refresh(session);
    return report.toLogPayload();
  },
);

class _BudgetedNetworkSource implements NetworkSource {
  const _BudgetedNetworkSource(this._source, this._budgeted);

  final NetworkSource _source;
  final BudgetedRequests _budgeted;

  @override
  Future<List<NetworkLine>> busLines() => _budgeted(_source.busLines);

  @override
  Future<RouteSequence> routeSequence(
    String lineId,
    TravelDirection direction,
  ) => _budgeted(() => _source.routeSequence(lineId, direction));
}
