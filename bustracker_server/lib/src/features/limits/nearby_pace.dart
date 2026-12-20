import 'dart:math' as math;

import 'package:bustracker_server/src/common/clock.dart';

import 'limits.dart';
import 'tfl_budget.dart';

/// How often the app should refresh its Nearby rows, set from TfL demand.
///
/// Every [Limits.nearbyPaceUpdate], when next asked, it compares the batch
/// requests asked of the [TflBudget] in the last minute (granted and
/// refused) with the budget's batch share. Over the share, the interval
/// grows by that ratio; under [Limits.nearbyShrinkBelow] of it, it shrinks
/// by that ratio; in between it holds. Each change is at most
/// [Limits.nearbyPaceStep] either way, within [Limits.nearbyMinInterval]
/// and [Limits.nearbyMaxInterval].
///
/// After a change nothing is looked at for [Limits.nearbyPaceSettle] plus
/// 1.1 × the new interval: until then the demand measured still includes
/// clients at the old pace, and acting on it would overshoot. Slower
/// refreshes mean fewer batch requests, so the interval settles where
/// Nearby demand fits the budget.
class NearbyPace {
  NearbyPace({DateTime Function()? clock, TflBudget? budget})
    : _clock = clock ?? utcNow,
      _budget = budget ?? TflBudget.shared {
    _lookedAt = _clock();
  }

  /// The process's pace, on the process's budget. Tests replace it with
  /// one on a fake clock and their own budget.
  static NearbyPace shared = NearbyPace();

  final DateTime Function() _clock;
  final TflBudget _budget;

  late DateTime _lookedAt;
  DateTime? _changedAt;
  Duration _interval = Limits.nearbyMinInterval;

  /// The current interval, updated first if an update is due.
  Duration get interval {
    final now = _clock();
    if (_due(now)) {
      _lookedAt = now;
      final next = _next(_interval);
      if (next != _interval) {
        _interval = next;
        _changedAt = now;
      }
    }
    return _interval;
  }

  bool _due(DateTime now) {
    final sinceLook = now.difference(_lookedAt);
    // A clock that stepped back: look again from the new time.
    if (sinceLook.isNegative) return true;
    if (sinceLook < Limits.nearbyPaceUpdate) return false;
    final changedAt = _changedAt;
    if (changedAt == null) return true;
    final sinceChange = now.difference(changedAt);
    return sinceChange.isNegative ||
        sinceChange >= Limits.nearbyPaceSettle + _interval * 1.1;
  }

  Duration _next(Duration current) {
    final share = _budget.batchSharePerMinute;
    final asked = _budget.batchAskedInLastMinute();
    final ratio = share <= 0 ? Limits.nearbyPaceStep : asked / share;
    final double factor;
    if (ratio > 1) {
      factor = math.min(ratio, Limits.nearbyPaceStep);
    } else if (ratio < Limits.nearbyShrinkBelow) {
      factor = math.max(ratio, 1 / Limits.nearbyPaceStep);
    } else {
      return current;
    }
    final next = Duration(
      microseconds: (current.inMicroseconds * factor).round(),
    );
    if (next < Limits.nearbyMinInterval) return Limits.nearbyMinInterval;
    if (next > Limits.nearbyMaxInterval) return Limits.nearbyMaxInterval;
    return next;
  }
}
