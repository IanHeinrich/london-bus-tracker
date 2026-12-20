import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/along_line.dart';
import 'package:bustracker_lab/src/backtest/error_summary.dart';
import 'package:bustracker_lab/src/util/format.dart';

/// The acceleration noise densities (q, m²/s³) the tuning grid tries.
const List<double> tuningAccelerationNoise = [
  0.003,
  0.01,
  0.02,
  0.03,
  0.05,
  0.1,
  0.3,
  1,
];

/// The measurement sigmas (r, metres) the tuning grid tries.
const List<double> tuningMeasurementSigma = [10, 15, 20, 30, 50, 75, 100];

/// A grid of Kalman tunings scored along the route line, each cell holding
/// the median and p90 error at the next fix: rows are q, columns are r.
///
/// Every other parameter comes from [base].
String kalmanTuningReport(
  LinePlacement placement, {
  KalmanParameters base = const KalmanParameters(),
  EstimatorLimits limits = const EstimatorLimits(),
  List<double> accelerationNoise = tuningAccelerationNoise,
  List<double> measurementSigma = tuningMeasurementSigma,
}) {
  final out = StringBuffer()
    ..writeln()
    ..writeln(
      'KALMAN TUNING: median / p90 error at the next fix, rows q (m²/s³), '
      'columns r (m)',
    )
    ..writeln(
      [
        'q \\ r'.padRight(8),
        for (final r in measurementSigma) '${compactNumber(r)}m'.padLeft(11),
      ].join(),
    );
  for (final q in accelerationNoise) {
    final cells = <String>[];
    for (final r in measurementSigma) {
      final model = kalmanModel(
        KalmanParameters(
          accelerationNoiseDensity: q,
          measurementSigma: r,
          initialSpeed: base.initialSpeed,
          initialSpeedSigma: base.initialSpeedSigma,
          maxSpeed: base.maxSpeed,
        ),
      );
      final summary = ErrorSummary.of(
        scoreAlongLine(placement, [model], limits: limits)[model.name]!,
      );
      cells.add(
        '${_rounded(summary.median)} / ${_rounded(summary.p90)}'.padLeft(11),
      );
    }
    out.writeln([compactNumber(q).padRight(8), ...cells].join());
  }
  return out.toString();
}

String _rounded(double? x) => x == null ? '-' : x.toStringAsFixed(0);
