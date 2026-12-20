import 'dart:math' as math;

import 'package:bustracker_core/src/estimation/along_track_estimator.dart';

/// The tuning of a [KalmanAlongTrackEstimator].
///
/// [accelerationNoiseDensity] and [measurementSigma] were tuned with the lab
/// backtest (`dart run bustracker_lab backtest ... --tune`) on route 73 along
/// the line, 143 predictions from a 10-minute Sunday capture: median 68 m,
/// p90 156 m at the next fix, against 73 m / 227 m for constant velocity and
/// 75 m / 174 m for smoothed speed. The grid search plateaus at q 0.01-0.03
/// and r 30-75 m; the defaults sit in the middle. Re-tune them on a
/// weekday-peak capture. The other defaults are reasoned from the feed.
class KalmanParameters {
  /// Creates parameters; every argument defaults to the documented value.
  const KalmanParameters({
    this.accelerationNoiseDensity = 0.02,
    this.measurementSigma = 50,
    this.initialSpeed = 0,
    this.initialSpeedSigma = 10,
    this.maxSpeed = 20,
  }) : assert(accelerationNoiseDensity >= 0),
       assert(measurementSigma > 0),
       assert(initialSpeedSigma > 0),
       assert(maxSpeed > 0),
       assert(initialSpeed >= 0 && initialSpeed <= maxSpeed);

  /// Spectral density q of the white-noise acceleration, in m²/s³.
  ///
  /// Over a gap of dt seconds the speed variance grows by q·dt and the
  /// position variance by q·dt³/3. Default 0.02, tuned by the lab backtest
  /// (plateau 0.01-0.03): over a typical 45 s gap the speed drifts by about
  /// 0.95 m/s (1 sigma). The speed is a smoothed average over several fixes
  /// rather than a reaction to each one; the reasoned starting value of 0.3,
  /// which let the speed swing about 3.7 m/s per gap, chased stop-and-go and
  /// scored worse than constant velocity (median 81 m, p90 224 m).
  final double accelerationNoiseDensity;

  /// 1-sigma error of a fix's arc length, in metres, as the filter models it.
  ///
  /// Default 50 m, tuned by the lab backtest (plateau 30-75 m). Real GPS
  /// error is far smaller (route 73 sits a median 6 m, p90 17 m, from the
  /// line), so this is a smoothing knob, not a GPS noise figure: it soaks up
  /// the stop-and-go motion the constant-velocity model does not represent.
  /// It was tuned on a 10-minute Sunday capture; re-tune it on a
  /// weekday-peak capture.
  final double measurementSigma;

  /// Speed assumed from the first fix until the second, in m/s.
  ///
  /// Default 0: with one fix there is no evidence of motion, so the estimate
  /// holds rather than guesses. A per-segment speed prior can go here later.
  final double initialSpeed;

  /// 1-sigma uncertainty of [initialSpeed], in m/s.
  ///
  /// Default 10 m/s: wide enough to cover a stopped bus and one at the
  /// [maxSpeed] within 2 sigma, so the second fix sets the speed almost
  /// entirely.
  final double initialSpeedSigma;

  /// The speed is clamped to at most this after each fix, in m/s.
  ///
  /// Default 20 m/s (72 km/h), above any London bus road's speed limit, so
  /// it only catches a speed driven up by a bad fix.
  final double maxSpeed;

  @override
  bool operator ==(Object other) =>
      other is KalmanParameters &&
      other.accelerationNoiseDensity == accelerationNoiseDensity &&
      other.measurementSigma == measurementSigma &&
      other.initialSpeed == initialSpeed &&
      other.initialSpeedSigma == initialSpeedSigma &&
      other.maxSpeed == maxSpeed;

  @override
  int get hashCode => Object.hash(
    accelerationNoiseDensity,
    measurementSigma,
    initialSpeed,
    initialSpeedSigma,
    maxSpeed,
  );

  @override
  String toString() =>
      'KalmanParameters(accelerationNoiseDensity: $accelerationNoiseDensity, '
      'measurementSigma: $measurementSigma, initialSpeed: $initialSpeed, '
      'initialSpeedSigma: $initialSpeedSigma, maxSpeed: $maxSpeed)';
}

/// A 1-D constant-velocity Kalman filter on the state [s, v], updated at each
/// fix's recorded time.
///
/// The process model is white-noise acceleration
/// ([KalmanParameters.accelerationNoiseDensity]); the measurement is the
/// fix's arc length ([KalmanParameters.measurementSigma]).
///
/// Between fixes the estimate only moves forward: after each fix the speed
/// is clamped to [0, [KalmanParameters.maxSpeed]]. A fix may still pull the
/// position back within its noise, so an estimate made before a fix can be
/// ahead of one made after it; smoothing that out is the client's job.
///
/// The filter resets itself when a fix lands more than
/// [EstimatorLimits.resetJumpMetres] behind the furthest position it has
/// estimated since it last reset. Measuring from the furthest position, not
/// the last fix, catches a bus moving steadily backwards in steps that are
/// each under the limit.
class KalmanAlongTrackEstimator implements AlongTrackEstimator {
  /// Creates a filter with the given [parameters] and robustness [limits].
  KalmanAlongTrackEstimator({
    this.parameters = const KalmanParameters(),
    this.limits = const EstimatorLimits(),
  });

  /// The filter's tuning.
  final KalmanParameters parameters;

  /// The robustness limits this estimator applies.
  final EstimatorLimits limits;

  AlongTrackObservation? _last;

  // State and covariance at the last accepted fix's recorded time.
  double _s = 0;
  double _v = 0;
  double _pss = 0;
  double _psv = 0;
  double _pvv = 0;

  // The furthest position estimated after any fix since the last reset.
  double _maxS = 0;

  @override
  void observe(AlongTrackObservation o) {
    final last = _last;
    if (last != null) {
      if (!o.recordedAt.isAfter(last.recordedAt)) return;
      if (limits.isBackwardsJump(_maxS, o.s)) reset();
    }
    final previous = _last;
    _last = o;
    if (previous == null) {
      _initialise(o);
      return;
    }

    final dt =
        o.recordedAt.difference(previous.recordedAt).inMicroseconds /
        Duration.microsecondsPerSecond;
    _predict(dt);
    _correct(o.s);
    _maxS = math.max(_maxS, _s);
  }

  /// Moves the state and covariance on [dt] seconds.
  void _predict(double dt) {
    final q = parameters.accelerationNoiseDensity;
    final pss = _positionVarianceAfter(dt);
    final psv = _psv + dt * _pvv + q * dt * dt / 2;
    final pvv = _pvv + q * dt;
    _s = _s + _v * dt;
    _pss = pss;
    _psv = psv;
    _pvv = pvv;
  }

  /// Corrects the predicted state with a fix's arc length [measuredS].
  void _correct(double measuredS) {
    final r = parameters.measurementSigma * parameters.measurementSigma;
    final innovationVariance = _pss + r;
    final ks = _pss / innovationVariance;
    final kv = _psv / innovationVariance;
    final innovation = measuredS - _s;
    _s = _s + ks * innovation;
    _v = (_v + kv * innovation).clamp(0.0, parameters.maxSpeed);
    _pvv = _pvv - kv * _psv;
    _pss = (1 - ks) * _pss;
    _psv = (1 - ks) * _psv;
  }

  /// The variance of the position [dt] seconds on from the state.
  double _positionVarianceAfter(double dt) =>
      _pss +
      2 * dt * _psv +
      dt * dt * _pvv +
      parameters.accelerationNoiseDensity * dt * dt * dt / 3;

  void _initialise(AlongTrackObservation o) {
    _s = o.s;
    _v = parameters.initialSpeed;
    _pss = parameters.measurementSigma * parameters.measurementSigma;
    _psv = 0;
    _pvv = parameters.initialSpeedSigma * parameters.initialSpeedSigma;
    _maxS = o.s;
  }

  @override
  AlongTrackEstimate? estimateAt(DateTime t) {
    final last = _last;
    if (last == null) return null;
    final asOf = t.isAfter(last.recordedAt) ? t : last.recordedAt;
    final h = limits.horizonSeconds(last.recordedAt, t);
    return AlongTrackEstimate(
      s: _s + _v * h,
      v: limits.isBeyondHorizon(last.recordedAt, t) ? 0 : _v,
      sigmaS: math.sqrt(_positionVarianceAfter(h)),
      asOf: asOf,
    );
  }

  @override
  void reset() {
    _last = null;
    _s = 0;
    _v = 0;
    _pss = 0;
    _psv = 0;
    _pvv = 0;
    _maxS = 0;
  }
}
