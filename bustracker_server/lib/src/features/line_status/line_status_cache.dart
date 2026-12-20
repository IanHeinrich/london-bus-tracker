import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/feed_cache.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/feeds/tfl/line_status_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_line_status_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_shared_client.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// The statuses of all bus lines, fetched only when asked for and shared by
/// every caller for [ttl]: a [FeedCache] with one key, since one request
/// (`/Line/Mode/bus/Status`) covers every line.
///
/// Each fetch first takes [TflDemand.batch] from the [TflBudget]. A refusal
/// is remembered for [refusalMemory]: every call would otherwise count as
/// batch demand, which slows everyone's Nearby refreshes (`NearbyPace`).
///
/// What is kept is each status that is not Good Service; whether it is in
/// force is judged when an answer is built, so a held entry never serves a
/// status past its end.
///
/// One per process ([shared]); it is in memory only.
class LineStatusCache {
  LineStatusCache({
    LineStatusSource Function(Session session)? sourceFor,
    DateTime Function()? clock,
    TflBudget? budget,
  }) : this._(sourceFor ?? _tflSource, clock ?? utcNow, budget);

  LineStatusCache._(this._sourceFor, this._clock, TflBudget? budget)
    : _cache = FeedCache(
        failureMessage: 'Bus line statuses fetch failed',
        ttl: ttl,
        failureMemory: failureMemory,
        refusalMemory: refusalMemory,
        maxStaleAge: maxStaleAge,
        maxEntries: 1,
        clock: _clock,
        budget: budget,
      );

  /// TfL's statuses change a few times a day; a rider gains nothing from
  /// a fresher answer.
  static const Duration ttl = Duration(minutes: 5);

  /// How long after a failed fetch no new fetch is tried.
  static const Duration failureMemory = Duration(minutes: 1);

  /// How long after the budget refused a fetch it is not asked again.
  static const Duration refusalMemory = Duration(seconds: 10);

  /// The oldest answer served when a fetch fails or is held back.
  static const Duration maxStaleAge = Duration(minutes: 30);

  /// The most characters of a reason sent, the last being an ellipsis when
  /// TfL's was longer.
  static const int maxReasonChars = 1000;

  /// The process's cache, on TfL and the process's [TflBudget]. Tests
  /// replace it with one on a fake source and clock before calling the
  /// endpoint.
  static LineStatusCache shared = LineStatusCache(budget: TflBudget.shared);

  final LineStatusSource Function(Session session) _sourceFor;
  final DateTime Function() _clock;
  final FeedCache<List<ListedLineStatus>> _cache;

  /// The disruptions in force now on [lineIds] (normalised, lower case),
  /// fetching the statuses first if need be; null when they cannot be
  /// fetched and none under [maxStaleAge] old are held.
  Future<LineStatuses?> disruptionsFor(
    Session session,
    Set<String> lineIds,
  ) async {
    if (lineIds.isEmpty) {
      // Nothing to ask TfL about, so spend no budget on it.
      final now = _clock();
      return LineStatuses(serverTime: now, fetchedAt: now, disruptions: []);
    }
    final held = await _cache.get(
      session,
      'bus',
      () => _disrupted(session),
      demand: TflDemand.batch,
    );
    if (held == null) return null;
    final now = _clock();
    return LineStatuses(
      serverTime: now,
      fetchedAt: held.fetchedAt,
      disruptions: [
        for (final status in held.value)
          if (lineIds.contains(status.lineId) && status.inForceAt(now))
            _disruption(status, now),
      ],
    );
  }

  /// Every status that is not Good Service.
  Future<List<ListedLineStatus>> _disrupted(Session session) async => [
    for (final status in await _sourceFor(session).busStatuses())
      if (!status.isGood) status,
  ];
}

LineDisruption _disruption(ListedLineStatus status, DateTime now) {
  final period = status.periods.where((p) => p.covers(now)).firstOrNull;
  return LineDisruption(
    lineId: status.lineId,
    lineName: status.lineName,
    severity: status.severityText,
    reason: _trimmed(status.reason),
    diverted: status.diverted,
    validFrom: period?.from,
    validTo: period?.to,
  );
}

String? _trimmed(String? reason) {
  if (reason == null || reason.length <= LineStatusCache.maxReasonChars) {
    return reason;
  }
  return '${reason.substring(0, LineStatusCache.maxReasonChars - 1)}…';
}

LineStatusSource _tflSource(Session session) =>
    TflLineStatusSource(sharedTflClient(session));
