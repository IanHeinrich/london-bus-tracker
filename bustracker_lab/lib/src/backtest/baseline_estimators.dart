import 'dart:math' as math;

import 'package:bustracker_core/bustracker_core.dart';

/// Predicts the bus is still where its last fix put it.
///
/// The backtest's "hold last fix" model. Route 73 median error at the next
/// fix: 162 m.
class HoldLastEstimator extends _BaselineEstimator {
  /// Creates the estimator with the given robustness [limits].
  HoldLastEstimator({super.limits}) : super(sigmaGrowth: 5.3);

  @override
  double _speed(List<AlongTrackObservation> fixes) => 0;
}

/// Extrapolates at the speed between the last two fixes, never backwards.
///
/// The backtest's "constant velocity (2 fixes)" model:
/// `v = max(0, (s2 - s1) / (t2 - t1))`. With one fix it holds. Route 73 median
/// error at the next fix: 73 m.
class ConstantVelocityEstimator extends _BaselineEstimator {
  /// Creates the estimator with the given robustness [limits].
  ConstantVelocityEstimator({super.limits}) : super(sigmaGrowth: 2.4);

  @override
  double _speed(List<AlongTrackObservation> fixes) =>
      _clampedSpeed(fixes[fixes.length - 2], fixes.last);
}

/// Extrapolates at the average speed over the last three fixes, never
/// backwards.
///
/// The backtest's "smoothed speed (3 fixes)" model:
/// `v = max(0, (s2 - s0) / (t2 - t0))`. With two fixes it uses those two, and
/// with one it holds. Route 73 median error at the next fix: 75 m (p90 175 m).
class SmoothedSpeedEstimator extends _BaselineEstimator {
  /// Creates the estimator with the given robustness [limits].
  SmoothedSpeedEstimator({super.limits}) : super(sigmaGrowth: 2.5);

  @override
  double _speed(List<AlongTrackObservation> fixes) =>
      _clampedSpeed(fixes.first, fixes.last);
}

/// The history keeping and robustness rules the three baselines share.
///
/// A fix far behind the last one does not clear the history: the last three
/// accepted fixes are always used, and [EstimatorLimits.resetJumpMetres] is
/// ignored. The scorer skips such a fix instead.
///
/// The heuristic [AlongTrackEstimate.sigmaS] is [_sigmaAtFix] plus
/// [_sigmaGrowth] metres per second since the last fix. Each model's growth
/// rate is its route 73 median error at the next fix divided by 0.674 (the
/// median of a unit normal's absolute value) and by the typical 45 s gap.
abstract class _BaselineEstimator implements AlongTrackEstimator {
  _BaselineEstimator({
    this.limits = const EstimatorLimits(),
    required double sigmaGrowth,
  }) : _sigmaGrowth = sigmaGrowth;

  /// The robustness limits this estimator applies. Only
  /// [EstimatorLimits.maxHorizon] is used.
  final EstimatorLimits limits;

  final double _sigmaGrowth;

  /// Route 73 GPS sits a median 6 m (p90 17 m) from the route line.
  static const double _sigmaAtFix = 15;

  /// The model needs at most this many recent fixes.
  static const int _historyLength = 3;

  final List<AlongTrackObservation> _fixes = [];

  /// The model's speed given the recent [fixes], oldest first, of which
  /// there are at least two.
  double _speed(List<AlongTrackObservation> fixes);

  @override
  void observe(AlongTrackObservation o) {
    if (_fixes.isNotEmpty && !o.recordedAt.isAfter(_fixes.last.recordedAt)) {
      return;
    }
    _fixes.add(o);
    if (_fixes.length > _historyLength) _fixes.removeAt(0);
  }

  @override
  AlongTrackEstimate? estimateAt(DateTime t) {
    if (_fixes.isEmpty) return null;
    final last = _fixes.last;
    final asOf = t.isAfter(last.recordedAt) ? t : last.recordedAt;
    final h = limits.horizonSeconds(last.recordedAt, t);
    final v = _fixes.length < 2 ? 0.0 : _speed(_fixes);
    return AlongTrackEstimate(
      s: last.s + v * h,
      v: limits.isBeyondHorizon(last.recordedAt, t) ? 0 : v,
      sigmaS: _sigmaAtFix + _sigmaGrowth * h,
      asOf: asOf,
    );
  }

  @override
  void reset() => _fixes.clear();
}

double _clampedSpeed(AlongTrackObservation from, AlongTrackObservation to) {
  final seconds =
      to.recordedAt.difference(from.recordedAt).inMicroseconds /
      Duration.microsecondsPerSecond;
  return math.max(0.0, (to.s - from.s) / seconds);
}
