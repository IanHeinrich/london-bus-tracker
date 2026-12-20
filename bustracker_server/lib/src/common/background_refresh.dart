import 'dart:async';
import 'dart:io' show stderr;

import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

/// One run of a job per process at a time: a call while it runs joins that
/// run rather than starting a second. [whenDone] runs after each run ends,
/// however it ends.
class SingleRun<T> {
  SingleRun({this.whenDone});

  final void Function()? whenDone;

  Future<T>? _running;

  /// The running run's result, or that of a new one from [start].
  Future<T> call(Future<T> Function() start) =>
      _running ??= start().whenComplete(() {
        _running = null;
        whenDone?.call();
      });
}

/// Holds each request of a background refresh until the TfL budget lets
/// it through as [TflDemand.background], so riders come first.
class BudgetedRequests {
  BudgetedRequests(this._budget, this._deadline);

  final TflBudget _budget;
  final DateTime _deadline;

  /// [request]'s answer, asked once the budget allows. Throws
  /// `TimeoutException` once that wait would pass the refresh's deadline.
  Future<T> call<T>(Future<T> Function() request) async {
    await _budget.take(deadline: _deadline);
    return request();
  }
}

/// Runs [refresh] against TfL through [budget] (the process's own when
/// null), logging the payload it returns as `<name> finished`. Never
/// throws: a failure, including a request still waiting for the budget
/// [deadline] after the run started, is logged as `<name> failed`, so the
/// next scheduled run starts afresh.
Future<void> runBudgetedRefresh(
  Session session, {
  required String name,
  required TflBudget? budget,
  required Duration deadline,
  required Future<Map<String, Object>> Function(BudgetedRequests budgeted)
  refresh,
}) async {
  try {
    final tflBudget = budget ?? TflBudget.shared;
    final payload = await refresh(
      BudgetedRequests(tflBudget, tflBudget.now().add(deadline)),
    );
    await session.logger.info('$name finished', payload: payload);
  } catch (e, stackTrace) {
    // Any Object: this runs unawaited at boot and from the scheduler, where
    // an escaping error would be unhandled.
    await session.logger.error(
      '$name failed',
      exception: e,
      stackTrace: stackTrace,
    );
  }
}

/// Runs [refresh] once now, in a session of its own and unawaited, if
/// [needed] says the stored data is missing or incomplete, so a fresh
/// database does not wait for the schedule. Skipped in the test run mode.
/// A failure is logged as `Initial <name> failed`; boot never sees it.
void refreshAtBootIf(
  Serverpod pod, {
  required String name,
  required Future<bool> Function(Session session) needed,
  required Future<void> Function(Session session) refresh,
}) {
  if (pod.runMode == ServerpodRunMode.test) return;
  final message = 'Initial ${name.toLowerCase()} failed';
  Future<void> run() async {
    final session = await pod.createSession();
    try {
      if (await needed(session)) await refresh(session);
    } catch (e, stackTrace) {
      await session.logger.error(
        message,
        exception: e,
        stackTrace: stackTrace,
      );
    } finally {
      await session.close();
    }
  }

  unawaited(
    run().catchError((Object e) {
      // Only reached if opening the session or logging itself failed.
      stderr.writeln('$message: ${e.runtimeType}');
    }),
  );
}
