/// One scored prediction: how far ahead it looked and how wrong it was.
class ScoredPrediction {
  const ScoredPrediction(this.horizonSeconds, this.errorMetres);

  /// Seconds from the last fix fed to the model to the fix it predicted.
  final double horizonSeconds;

  /// Distance from the prediction to the fix, in metres.
  final double errorMetres;
}

/// The longest horizon scored, in seconds: past five minutes the next fix
/// says more about a gap in the feed than about the model.
const maxHorizonSeconds = 300;

/// Whether a prediction [seconds] ahead is scored: in (0,
/// [maxHorizonSeconds]).
bool isScoredHorizon(double seconds) =>
    seconds > 0 && seconds < maxHorizonSeconds;

/// The horizon buckets reported, in seconds: [low, high).
const List<(int, int)> horizonBuckets = [
  (0, 20),
  (20, 45),
  (45, 75),
  (75, maxHorizonSeconds),
];

/// The error statistics reported for one model.
class ErrorSummary {
  /// Summarises [predictions], which may be empty.
  factory ErrorSummary.of(List<ScoredPrediction> predictions) {
    final errors = [for (final p in predictions) p.errorMetres]..sort();
    return ErrorSummary._(
      n: errors.length,
      median: medianOf(errors),
      p90: percentile90Of(errors),
      medianByHorizon: [
        for (final (lo, hi) in horizonBuckets)
          _medianOrNull([
            for (final p in predictions)
              if (p.horizonSeconds >= lo && p.horizonSeconds < hi)
                p.errorMetres,
          ]),
      ],
    );
  }

  ErrorSummary._({
    required this.n,
    required this.median,
    required this.p90,
    required this.medianByHorizon,
  });

  final int n;

  /// Median error in metres, or null with no predictions.
  final double? median;

  /// 90th percentile error in metres, as [percentile90Of] takes it, or null
  /// with no predictions.
  final double? p90;

  /// Median error in each of [horizonBuckets], or null for an empty bucket.
  final List<double?> medianByHorizon;
}

/// The median of [sorted], averaging the middle two of an even count, as
/// Python's `statistics.median` does, or null if [sorted] is empty.
double? medianOf(List<double> sorted) {
  if (sorted.isEmpty) return null;
  final mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid]
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

/// The 90th percentile of [sorted] as `sorted[int(.9 * n)]`, or null if
/// [sorted] is empty.
double? percentile90Of(List<double> sorted) =>
    sorted.isEmpty ? null : sorted[(0.9 * sorted.length).floor()];

double? _medianOrNull(List<double> values) => medianOf(values..sort());
