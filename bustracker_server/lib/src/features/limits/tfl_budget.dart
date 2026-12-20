import 'dart:async';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/crash_log.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

import 'limits.dart';
import 'load_test_limits.dart';
import 'token_bucket.dart';

/// Who a TfL request is for, which decides how much of the budget it may
/// use.
enum TflDemand {
  /// A stop the rider opened, or a bus: may use the whole budget.
  rider,

  /// A refresh of several stops at once (Nearby rows, the Your stops board)
  /// or of the line statuses: only while more than [TflBudget.batchReserve]
  /// remains.
  batch,

  /// The nightly network and hourly camera refreshes: wait until more than
  /// [TflBudget.batchReserve] remains, or, after
  /// [TflBudget.backgroundPatience], for any token at all.
  background,
}

/// The process's allowance of TfL requests, shared by every caller, sized
/// below the key's limit so clients cannot exhaust it.
///
/// A token bucket in front of `TflClient`, which goes on spacing the
/// requests it lets through. A request the budget cannot serve now is not
/// queued: arrivals serve what the cache holds instead, or nothing. Only
/// the background refreshes, one request at a time, wait.
class TflBudget {
  TflBudget({
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    this.perMinute = Limits.tflPerMinute,
    this.capacity = Limits.tflBurst,
    this.batchReserve = Limits.tflBatchReserve,
    this.backgroundPatience = Limits.tflBackgroundPatience,
    void Function(Map<String, Object> use)? useLog,
  }) : _clock = clock ?? utcNow,
       _delay = delay ?? Future<void>.delayed,
       _useLog = useLog {
    _bucket = TokenBucket(
      capacity: capacity,
      perMinute: perMinute,
      now: _clock(),
    );
  }

  /// The process's budget. In a load test ([LoadTestLimits]) it logs its
  /// use once a minute.
  static TflBudget shared = TflBudget(
    useLog: LoadTestLimits.enabled ? _logUse : null,
  );

  final double perMinute;

  /// The most requests let through at once.
  final int capacity;

  /// The share of [capacity] that [TflDemand.batch] and
  /// [TflDemand.background] leave for [TflDemand.rider].
  final double batchReserve;

  /// How long [take] waits above the reserve before it may dip into it.
  final Duration backgroundPatience;

  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;
  late final TokenBucket _bucket;

  /// Where a count of the requests granted and refused goes, about once a
  /// minute; nowhere when null.
  final void Function(Map<String, Object> use)? _useLog;
  DateTime? _useSince;
  int _granted = 0;
  int _refused = 0;

  /// [TflDemand.batch] requests asked for, per second of the last minute:
  /// slot `s % 60` counts second `s` when it holds that second.
  final List<int> _batchSecond = List.filled(60, -1);
  final List<int> _batchAsked = List.filled(60, 0);

  /// The requests a minute [TflDemand.batch] may use: the rate less the
  /// reserve's share.
  double get batchSharePerMinute => perMinute * (1 - batchReserve);

  /// [TflDemand.batch] requests asked for in the last minute, granted or
  /// refused: what batch callers want, not only what they got.
  int batchAskedInLastMinute() {
    final second = _second(_clock());
    var asked = 0;
    for (var i = 0; i < 60; i++) {
      final at = _batchSecond[i];
      if (at > second - 60 && at <= second) asked += _batchAsked[i];
    }
    return asked;
  }

  /// Takes one request's worth for [demand] if the budget allows it now.
  bool tryTake(TflDemand demand) {
    final now = _clock();
    final granted = _bucket.tryTake(now, keep: _keep(demand));
    _noteUse(now, granted: granted);
    if (demand == TflDemand.batch) _noteBatch(now);
    return granted;
  }

  /// The budget's clock now.
  DateTime now() => _clock();

  /// The requests that could be let through at once now, out of
  /// [capacity].
  double tokensLeft() => _bucket.tokensAt(_clock());

  /// Takes one request's worth for [TflDemand.background], waiting until
  /// the budget allows it: above the reserve at first, from the reserve
  /// too once it has waited [backgroundPatience]. Meant for one caller at a
  /// time.
  ///
  /// Throws [TimeoutException], without waiting, when the token would come
  /// after [deadline].
  Future<void> take({DateTime? deadline}) async {
    final started = _clock();
    while (true) {
      final now = _clock();
      final waited = now.difference(started);
      final patient = waited >= backgroundPatience;
      final keep = patient ? 0.0 : _keep(TflDemand.background);
      if (_bucket.tryTake(now, keep: keep)) {
        _noteUse(now, granted: true);
        return;
      }
      var wait = _bucket.waitFor(now, keep: keep);
      if (!patient && backgroundPatience - waited < wait) {
        wait = backgroundPatience - waited;
      }
      if (deadline != null && now.add(wait).isAfter(deadline)) {
        throw TimeoutException('No TfL budget before the deadline');
      }
      await _delay(wait);
    }
  }

  /// Counts one request granted or refused, logging the counts once a
  /// minute has passed since the last log.
  void _noteUse(DateTime now, {required bool granted}) {
    final log = _useLog;
    if (log == null) return;
    final since = _useSince ??= now;
    final elapsed = now.difference(since);
    if (elapsed >= const Duration(minutes: 1)) {
      log({
        'granted': _granted,
        'refused': _refused,
        'seconds': elapsed.inSeconds,
        'tokensLeft': _bucket.tokensAt(now),
        'capacity': capacity,
      });
      _useSince = now;
      _granted = 0;
      _refused = 0;
    }
    if (granted) {
      _granted++;
    } else {
      _refused++;
    }
  }

  void _noteBatch(DateTime now) {
    final second = _second(now);
    final slot = second % 60;
    if (_batchSecond[slot] != second) {
      _batchSecond[slot] = second;
      _batchAsked[slot] = 0;
    }
    _batchAsked[slot]++;
  }

  double _keep(TflDemand demand) =>
      demand == TflDemand.rider ? 0 : batchReserve * capacity;
}

int _second(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

/// Logs [use] through a session of its own: the budget is asked from places
/// that have none to hand. Never throws into the caller.
void _logUse(Map<String, Object> use) {
  Future<void> log() async {
    final session = await Serverpod.instance.createSession(
      enableLogging: false,
    );
    try {
      await session.logger.info('TfL budget use', payload: use);
    } finally {
      await session.close();
    }
  }

  unawaited(
    log().catchError((Object e, StackTrace stackTrace) {
      return logCrash(null, 'TfL budget use log failed', e, stackTrace);
    }),
  );
}
