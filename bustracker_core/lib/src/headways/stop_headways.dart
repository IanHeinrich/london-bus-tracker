/// The thresholds [stopHeadways] uses, as configuration.
///
/// All are provisional until a weekday capture is analysed.
class StopHeadwayThresholds {
  /// Creates thresholds; every argument defaults to the documented value.
  const StopHeadwayThresholds({
    this.togetherWithin = const Duration(minutes: 2),
    this.gapAfterTogether = const Duration(minutes: 10),
    this.loneGap = const Duration(minutes: 15),
    this.predictionHorizon = const Duration(minutes: 30),
  });

  /// How close in expected arrival time consecutive buses must be to arrive
  /// together at a stop.
  ///
  /// Default 2 min: closer than a rider would wait to let one go.
  final Duration togetherWithin;

  /// The shortest wait after buses arriving together that is reported,
  /// whether to the next arrival or to the end of [predictionHorizon].
  ///
  /// Default 10 min.
  final Duration gapAfterTogether;

  /// The shortest wait after a bus arriving alone that is reported.
  ///
  /// Default 15 min: longer than [gapAfterTogether], as without a pair
  /// ahead of it the gap is less clearly the bunching's doing.
  final Duration loneGap;

  /// How far ahead TfL predicts arrivals: an empty stretch after the last
  /// prediction is known empty only up to here.
  ///
  /// Default 30 min.
  final Duration predictionHorizon;
}

/// A note about the spacing of one line's arrivals at a stop, on the
/// arrival where the wait starts: see [stopHeadways].
sealed class StopHeadway {
  /// Creates a note on the arrival [afterKey].
  const StopHeadway({required this.afterKey});

  /// The key of the arrival the wait starts after.
  final String afterKey;
}

/// Buses arriving together, then a long wait: "Two together, then 16 min
/// gap", or "Two together, then nothing for 25+ min".
///
/// Exactly one of [gap] and [nothingFor] is set.
final class TogetherThenGap extends StopHeadway {
  /// Creates a note that [count] buses arrive together, the last being
  /// [afterKey], followed by [gap] or [nothingFor].
  const TogetherThenGap({
    required super.afterKey,
    required this.count,
    this.gap,
    this.nothingFor,
  });

  /// How many buses arrive together, at least two.
  final int count;

  /// The wait from the last of them to the next arrival, when one is
  /// predicted.
  final Duration? gap;

  /// When no arrival is predicted after them: how much of the prediction
  /// horizon is left after the last of them, floored to 5 min.
  final Duration? nothingFor;

  @override
  String toString() =>
      'TogetherThenGap($afterKey, $count, gap: $gap, nothingFor: $nothingFor)';
}

/// A bus arriving alone, then a long wait: "16 min gap after this one".
final class LoneGap extends StopHeadway {
  /// Creates a note of a [gap] after the arrival [afterKey].
  const LoneGap({required super.afterKey, required this.gap});

  /// The wait from this arrival to the next.
  final Duration gap;

  @override
  String toString() => 'LoneGap($afterKey, $gap)';
}

/// The notes on the spacing of one line's arrivals [due] at a stop, each
/// with a [key] the caller chooses and its [expected] time, in arrival
/// order. [due] need not be sorted.
///
/// Consecutive arrivals within [StopHeadwayThresholds.togetherWithin] of each
/// other arrive together. After such a group, a wait of at least
/// [StopHeadwayThresholds.gapAfterTogether] to the next arrival gives a
/// [TogetherThenGap] with its gap; with no next arrival, the rest of the
/// [StopHeadwayThresholds.predictionHorizon] from [now], floored to 5 min,
/// gives one with `nothingFor` when that is at least
/// [StopHeadwayThresholds.gapAfterTogether]: a shorter stretch past the last
/// prediction is too likely a trip TfL has not begun predicting. After a bus
/// arriving alone, a wait of at least [StopHeadwayThresholds.loneGap] to the
/// next arrival gives a [LoneGap].
List<StopHeadway> stopHeadways(
  List<({String key, DateTime expected})> due, {
  required DateTime now,
  StopHeadwayThresholds thresholds = const StopHeadwayThresholds(),
}) {
  final sorted = [...due]..sort((a, b) => a.expected.compareTo(b.expected));
  final horizon = now.add(thresholds.predictionHorizon);
  final notes = <StopHeadway>[];
  var i = 0;
  while (i < sorted.length) {
    var end = i;
    while (end + 1 < sorted.length &&
        sorted[end + 1].expected.difference(sorted[end].expected) <=
            thresholds.togetherWithin) {
      end++;
    }
    final last = sorted[end];
    final next = end + 1 < sorted.length ? sorted[end + 1] : null;
    final gap = next?.expected.difference(last.expected);
    final count = end - i + 1;
    if (count >= 2) {
      if (gap != null) {
        if (gap >= thresholds.gapAfterTogether) {
          notes.add(
            TogetherThenGap(afterKey: last.key, count: count, gap: gap),
          );
        }
      } else {
        final left = horizon.difference(last.expected);
        final nothingFor = Duration(minutes: left.inMinutes ~/ 5 * 5);
        if (nothingFor >= thresholds.gapAfterTogether) {
          notes.add(
            TogetherThenGap(
              afterKey: last.key,
              count: count,
              nothingFor: nothingFor,
            ),
          );
        }
      }
    } else if (gap != null && gap >= thresholds.loneGap) {
      notes.add(LoneGap(afterKey: last.key, gap: gap));
    }
    i = end + 1;
  }
  return notes;
}
