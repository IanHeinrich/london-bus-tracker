/// One map-matched GPS fix: where the bus was along its route line, and when.
class AlongTrackObservation {
  /// Creates an observation of arc length [s] metres at [recordedAt].
  const AlongTrackObservation(this.recordedAt, this.s);

  /// When the fix was taken (the feed's `RecordedAtTime`), not when it arrived.
  final DateTime recordedAt;

  /// Metres along the route line from its start.
  final double s;

  @override
  bool operator ==(Object other) =>
      other is AlongTrackObservation &&
      other.recordedAt == recordedAt &&
      other.s == s;

  @override
  int get hashCode => Object.hash(recordedAt, s);

  @override
  String toString() => 'AlongTrackObservation($recordedAt, $s)';
}

/// An estimator's belief about a bus's position along its route at [asOf].
class AlongTrackEstimate {
  /// Creates an estimate of position [s] and speed [v] at [asOf], with
  /// 1-sigma position uncertainty [sigmaS].
  const AlongTrackEstimate({
    required this.s,
    required this.v,
    required this.sigmaS,
    required this.asOf,
  });

  /// Estimated metres along the route line from its start.
  final double s;

  /// Estimated speed along the route in metres per second. Never negative.
  final double v;

  /// 1-sigma uncertainty of [s] in metres. Baseline estimators report a
  /// heuristic rather than a modelled variance.
  final double sigmaS;

  /// The time this estimate describes.
  final DateTime asOf;

  @override
  bool operator ==(Object other) =>
      other is AlongTrackEstimate &&
      other.s == s &&
      other.v == v &&
      other.sigmaS == sigmaS &&
      other.asOf == asOf;

  @override
  int get hashCode => Object.hash(s, v, sigmaS, asOf);

  @override
  String toString() =>
      'AlongTrackEstimate(s: $s, v: $v, sigmaS: $sigmaS, asOf: $asOf)';
}

/// Estimates one bus's position along its route line from sparse, delayed
/// GPS fixes.
///
/// Every implementation follows the same robustness rules:
/// - an observation not newer than the last accepted one is ignored;
/// - [estimateAt] extrapolates at most [EstimatorLimits.maxHorizon] past the
///   last fix and holds the position there after that.
///
/// The shipping estimator also resets itself when the bus moves more than
/// [EstimatorLimits.resetJumpMetres] backwards. The lab's baselines do not:
/// the backtest's scorer skips such fixes instead.
///
/// The caller resets the estimator when the bus changes direction or route.
abstract interface class AlongTrackEstimator {
  /// Feeds one map-matched fix to the estimator.
  void observe(AlongTrackObservation o);

  /// The estimate at [t], or null before any observation.
  ///
  /// A [t] earlier than the last fix gives the estimate at that fix.
  AlongTrackEstimate? estimateAt(DateTime t);

  /// Forgets every observation, as if newly created.
  void reset();
}

/// The robustness limits shared by every [AlongTrackEstimator].
class EstimatorLimits {
  /// Creates limits with the given [maxHorizon] and [resetJumpMetres].
  const EstimatorLimits({
    this.maxHorizon = const Duration(seconds: 300),
    this.resetJumpMetres = 50,
  }) : assert(resetJumpMetres >= 0);

  /// How far past the last fix an estimate may extrapolate.
  ///
  /// Default 300 s. Fixes arrive about every 45 s (90% within 60 s), so five
  /// minutes without one means the bus has dropped out of the feed and
  /// extrapolating further only invents progress. The backtest scores
  /// horizons under 300 s for the same reason.
  final Duration maxHorizon;

  /// A fix more than this many metres behind the furthest position the
  /// estimator has reached since it last reset resets it.
  ///
  /// Only estimators that reset themselves use it; the lab's baselines
  /// ignore it.
  /// Default 50 m, matching the backtest's turnaround filter. GPS sits a
  /// median 6 m (p90 17 m) from the route line, so a real bus never appears to
  /// move this far backwards; it means a turnaround or a matching change.
  final double resetJumpMetres;

  /// Whether a fix at [newS] is more than [resetJumpMetres] behind
  /// [furthestS], the furthest position reached since the last reset.
  bool isBackwardsJump(double furthestS, double newS) =>
      newS < furthestS - resetJumpMetres;

  /// Seconds from [from] to [to], at least zero and at most [maxHorizon].
  double horizonSeconds(DateTime from, DateTime to) {
    final micros = to.difference(from).inMicroseconds;
    final capped = micros.clamp(0, maxHorizon.inMicroseconds);
    return capped / Duration.microsecondsPerSecond;
  }

  /// Whether [to] is more than [maxHorizon] after [from].
  bool isBeyondHorizon(DateTime from, DateTime to) =>
      to.difference(from) > maxHorizon;

  @override
  bool operator ==(Object other) =>
      other is EstimatorLimits &&
      other.maxHorizon == maxHorizon &&
      other.resetJumpMetres == resetJumpMetres;

  @override
  int get hashCode => Object.hash(maxHorizon, resetJumpMetres);
}
