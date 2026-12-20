import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/along_line.dart';
import 'package:bustracker_lab/src/backtest/error_summary.dart';
import 'package:bustracker_lab/src/backtest/kalman_tuning.dart';
import 'package:bustracker_lab/src/backtest/straight_line_models.dart';
import 'package:bustracker_lab/src/backtest/tracks.dart';

/// What a backtest run scores.
class BacktestOptions {
  /// The defaults score route 73 with core's estimator defaults, taking
  /// `DirectionRef` as truth.
  const BacktestOptions({
    this.line = '73',
    this.useMatcher = false,
    this.kalman = const KalmanParameters(),
    this.limits = const EstimatorLimits(),
    this.tune = false,
  });

  /// The line whose route line the along-line models run on.
  final String line;

  /// Whether core's [MapMatcher] places the fixes, rather than taking
  /// `DirectionRef` as truth.
  final bool useMatcher;

  final KalmanParameters kalman;

  /// The robustness limits given to every along-line estimator.
  final EstimatorLimits limits;

  /// Whether to add the Kalman tuning grid to the report.
  final bool tune;
}

/// The capture and route lines a backtest runs over.
class BacktestInputs {
  const BacktestInputs(this.tracks, this.lines, {this.buses = 'all buses'});

  /// Reads a `polls.jsonl` capture at [pollsPath] and the TfL Route/Sequence
  /// files at [outboundPath] and [inboundPath].
  factory BacktestInputs.read({
    required String pollsPath,
    required String outboundPath,
    required String inboundPath,
  }) => BacktestInputs(readVehicleTracks(pollsPath), {
    RouteDirection.outbound: readRouteLine(outboundPath),
    RouteDirection.inbound: readRouteLine(inboundPath),
  });

  /// Each vehicle's fixes, keyed by vehicle reference.
  final Map<String, List<CapturedFix>> tracks;

  /// The route's line for each direction.
  final Map<RouteDirection, RouteLine> lines;

  /// Which buses [tracks] holds, for the report: all of them, or those
  /// read for one line.
  final String buses;
}

/// Thrown by [backtestReport] when no vehicle on the line has a fix that
/// can be placed on its route line.
class NoScorableFixesException implements Exception {
  const NoScorableFixesException(this.line);

  final String line;

  @override
  String toString() => 'no scorable fixes for line $line';
}

/// The backtest report for [inputs]: straight-line models on every
/// vehicle, the GPS offset from the route line, and core's estimators along
/// it. With [BacktestOptions.tune], the Kalman tuning grid follows.
///
/// The README's Backtest section says how the predictions are scored.
///
/// Throws a [NoScorableFixesException] if no fix on [BacktestOptions.line]
/// can be placed on the route line.
String backtestReport(BacktestInputs inputs, BacktestOptions options) {
  final out = StringBuffer();
  _writeTable(
    out,
    'FREE SPACE: ${inputs.buses} (${inputs.tracks.length} with 4+ fixes), '
    'straight-line extrapolation',
    scoreStraightLine(inputs.tracks),
  );

  final placement = placeOnLine(
    inputs.tracks,
    line: options.line,
    lines: inputs.lines,
    useMatcher: options.useMatcher,
  );
  final offsets = placement.offsets..sort();
  if (offsets.isEmpty) throw NoScorableFixesException(options.line);
  out
    ..writeln()
    ..writeln(
      'route ${options.line} GPS distance from TfL route line: '
      'median ${_metres(medianOf(offsets))}, '
      'p90 ${_metres(percentile90Of(offsets))}, '
      'max ${_metres(offsets.lastOrNull)}',
    );

  final comparison = placement.comparison;
  if (comparison != null) {
    final shifts = comparison.sameDirectionShifts..sort();
    final moved = shifts.where((s) => s > 1).length;
    out
      ..writeln()
      ..writeln(
        'map matcher vs DirectionRef: ${comparison.otherDirection} of '
        '${comparison.fixes} fixes matched to the other direction; '
        '$moved of ${shifts.length} same-direction fixes moved more than 1m '
        '(median ${_metres(medianOf(shifts))}, max ${_metres(shifts.lastOrNull)})',
      );
  }

  final notes = [
    if (options.useMatcher) 'core MapMatcher',
    if (options.limits.resetJumpMetres.isInfinite) 'no reset on jumps',
  ];
  _writeTable(
    out,
    'ALONG ROUTE ${options.line} (1-D, arc length along the polyline'
    '${notes.map((n) => ', $n').join()})',
    scoreAlongLine(
      placement,
      alongLineModels(kalman: options.kalman),
      limits: options.limits,
    ),
  );
  if (options.tune) {
    out.write(
      kalmanTuningReport(
        placement,
        base: options.kalman,
        limits: options.limits,
      ),
    );
  }
  return out.toString();
}

void _writeTable(
  StringBuffer out,
  String title,
  Map<String, List<ScoredPrediction>> errorsByModel,
) {
  out
    ..writeln()
    ..writeln(title)
    ..writeln(
      '${'model'.padRight(28)} ${'n'.padLeft(6)} ${'median'.padLeft(8)} '
      '${'p90'.padLeft(8)}   median error by horizon',
    );
  errorsByModel.forEach((model, predictions) {
    final summary = ErrorSummary.of(predictions);
    final byHorizon = [
      for (final (i, (lo, hi)) in horizonBuckets.indexed)
        '$lo-${hi}s: ${_metres(summary.medianByHorizon[i])}',
    ].join('  ');
    out.writeln(
      '${model.padRight(28)} ${'${summary.n}'.padLeft(6)} '
      '${_metres(summary.median).padLeft(8)} '
      '${_metres(summary.p90).padLeft(8)}   $byHorizon',
    );
  });
}

String _metres(double? m) => m == null ? '-' : '${m.toStringAsFixed(0)}m';
