import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/baseline_estimators.dart';
import 'package:bustracker_lab/src/backtest/error_summary.dart';
import 'package:bustracker_lab/src/backtest/straight_line_models.dart';
import 'package:bustracker_lab/src/backtest/tracks.dart';
import 'package:bustracker_lab/src/util/format.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// An estimator to score along the route line.
class AlongLineModel {
  const AlongLineModel(this.name, this.create);

  final String name;

  /// Builds a fresh estimator for one vehicle with the given limits.
  final AlongTrackEstimator Function(EstimatorLimits limits) create;
}

/// The three baselines and the Kalman filter with [kalman], in report order.
List<AlongLineModel> alongLineModels({
  KalmanParameters kalman = const KalmanParameters(),
}) => [
  AlongLineModel(holdLastModel, (l) => HoldLastEstimator(limits: l)),
  AlongLineModel(
    constantVelocityModel,
    (l) => ConstantVelocityEstimator(limits: l),
  ),
  AlongLineModel(smoothedSpeedModel, (l) => SmoothedSpeedEstimator(limits: l)),
  kalmanModel(kalman),
];

/// The Kalman filter with [parameters], named after its tuning.
AlongLineModel kalmanModel(KalmanParameters parameters) => AlongLineModel(
  'kalman (q ${compactNumber(parameters.accelerationNoiseDensity)}, '
  'r ${compactNumber(parameters.measurementSigma)})',
  (l) => KalmanAlongTrackEstimator(parameters: parameters, limits: l),
);

/// One fix placed on the route line.
class LineFix {
  const LineFix({
    required this.recordedAt,
    required this.direction,
    required this.s,
    required this.offsetMetres,
  });

  final DateTime recordedAt;

  /// The direction whose line the fix was placed on.
  final RouteDirection direction;

  /// Metres along that line.
  final double s;

  /// Distance from the fix to the line, in metres.
  final double offsetMetres;
}

/// How the map matcher's placements differ from taking `DirectionRef` as
/// truth and projecting onto the whole line.
class MatcherComparison {
  const MatcherComparison({
    required this.fixes,
    required this.otherDirection,
    required this.sameDirectionShifts,
  });

  final int fixes;

  /// Fixes the matcher put on the direction `DirectionRef` did not name.
  final int otherDirection;

  /// For each fix matched to `DirectionRef`'s direction, how far the
  /// matcher's arc length is from the plain projection's, in metres.
  final List<double> sameDirectionShifts;
}

/// Each selected vehicle's fixes placed on the route line.
class LinePlacement {
  const LinePlacement(this.tracks, {this.comparison});

  /// Each vehicle's fixes on the line, in time order.
  final List<List<LineFix>> tracks;

  /// How map matching differed from taking `DirectionRef` as truth, or null
  /// when `DirectionRef` was taken as truth.
  final MatcherComparison? comparison;

  /// Every fix's distance from the line, in metres.
  List<double> get offsets => [
    for (final track in tracks)
      for (final f in track) f.offsetMetres,
  ];
}

/// Places the fixes of the vehicles running [line] onto [lines].
///
/// A vehicle is selected when its last fix reports [line]. Its fixes are
/// placed in order up to the first without a usable `DirectionRef`.
///
/// Without [useMatcher], `DirectionRef` is taken as truth and each fix is
/// projected onto the whole of that direction's line.
/// With it, core's [MapMatcher] places each fix, given `DirectionRef` as the
/// hint and the vehicle's previous match.
LinePlacement placeOnLine(
  Map<String, List<CapturedFix>> tracks, {
  required String line,
  required Map<RouteDirection, RouteLine> lines,
  bool useMatcher = false,
}) {
  final matcher = useMatcher ? MapMatcher(lines) : null;
  final placed = <List<LineFix>>[];
  var compared = 0;
  var otherDirection = 0;
  final shifts = <double>[];
  for (final fixes in tracks.values) {
    if (fixes.last.line != line) continue;
    final track = <LineFix>[];
    MatchState? previous;
    DateTime? previousTime;
    for (final f in fixes) {
      final reported = directionFromRef(f.directionRef);
      final reportedLine = lines[reported];
      if (reported == null || reportedLine == null) break;
      final projected = reportedLine.project(f.position);
      if (matcher == null) {
        track.add(
          LineFix(
            recordedAt: f.recordedAt,
            direction: reported,
            s: projected.s,
            offsetMetres: projected.offsetMetres,
          ),
        );
        continue;
      }
      final match = matcher.match(
        f.position,
        hint: reported,
        previous: previous,
        sincePrevious: previousTime == null
            ? null
            : f.recordedAt.difference(previousTime),
      );
      previous = match.state;
      previousTime = f.recordedAt;
      compared++;
      if (match.direction == reported) {
        shifts.add((match.s - projected.s).abs());
      } else {
        otherDirection++;
      }
      track.add(
        LineFix(
          recordedAt: f.recordedAt,
          direction: match.direction,
          s: match.s,
          offsetMetres: match.offsetMetres,
        ),
      );
    }
    placed.add(track);
  }
  return LinePlacement(
    placed,
    comparison: matcher == null
        ? null
        : MatcherComparison(
            fixes: compared,
            otherDirection: otherDirection,
            sameDirectionShifts: shifts,
          ),
  );
}

/// Scores each of [models] on [placement].
///
/// Each vehicle gets a fresh estimator, which observes its fixes in order.
/// Before observing fix k+1, from k = 2 on, the estimate at fix k+1's time
/// is scored against fix k+1's arc length. A prediction is skipped when the
/// horizon is not in (0, [maxHorizonSeconds]) s or fix k+1 is more than
/// 50 m behind fix k (a turnaround or direction change). The scorer does
/// not reset the estimator when the direction changes. A turnaround is a
/// backwards jump: the prediction across it is skipped, the baselines keep
/// their history, and the Kalman filter resets itself.
///
/// [limits] go to every estimator; only the Kalman filter's reset reads
/// [EstimatorLimits.resetJumpMetres].
Map<String, List<ScoredPrediction>> scoreAlongLine(
  LinePlacement placement,
  List<AlongLineModel> models, {
  EstimatorLimits limits = const EstimatorLimits(),
}) => {
  for (final model in models)
    model.name: [
      for (final track in placement.tracks)
        ..._scoreTrack(track, model.create(limits)),
    ],
};

/// How far behind the last fix the next may be before it counts as a
/// turnaround, not GPS noise along the line.
const _turnaroundMetres = 50;

List<ScoredPrediction> _scoreTrack(
  List<LineFix> track,
  AlongTrackEstimator estimator,
) {
  final scored = <ScoredPrediction>[];
  for (var k = 0; k < track.length - 1; k++) {
    final fix = track[k];
    estimator.observe(AlongTrackObservation(fix.recordedAt, fix.s));
    if (k < 2) continue;
    final next = track[k + 1];
    final h = secondsBetween(fix.recordedAt, next.recordedAt);
    if (!isScoredHorizon(h) || next.s < fix.s - _turnaroundMetres) continue;
    final estimate = estimator.estimateAt(next.recordedAt)!;
    scored.add(ScoredPrediction(h, (estimate.s - next.s).abs()));
  }
  return scored;
}
