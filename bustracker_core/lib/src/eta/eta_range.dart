/// A range of arrival times around one prediction, by a simple heuristic.
///
/// The spread is 15% of the time to the stop, clamped to between
/// [minSpread] and [maxSpread], then widened by half the prediction's age.
/// The range is skewed late: a third of the spread before the expected time
/// and two thirds after.
class EtaRange {
  /// Creates a range from [earliest] to [latest] around [expected].
  const EtaRange({
    required this.earliest,
    required this.expected,
    required this.latest,
  });

  /// The range around a prediction of [expected], [timeToStation] away when
  /// it was made, and [predictionAge] old now (from TfL `timing.read`).
  ///
  /// A negative [timeToStation] or [predictionAge] counts as zero.
  factory EtaRange.around({
    required DateTime expected,
    required Duration timeToStation,
    Duration predictionAge = Duration.zero,
  }) {
    final spread = spreadFor(
      timeToStation: timeToStation,
      predictionAge: predictionAge,
    );
    final before = spread ~/ 3;
    return EtaRange(
      earliest: expected.subtract(before),
      expected: expected,
      latest: expected.add(spread - before),
    );
  }

  /// The narrowest spread before widening by age.
  static const Duration minSpread = Duration(seconds: 30);

  /// The widest spread before widening by age.
  static const Duration maxSpread = Duration(minutes: 4);

  /// The share of the time to the stop the spread covers.
  static const double spreadFraction = 0.15;

  /// How much each second of prediction age widens the spread. TfL
  /// predictions are refreshed about every 60 s and jump by 30 s to 3 min
  /// when they are, so an older one is less certain.
  static const double ageWidening = 0.5;

  /// The full width of the range for a prediction [timeToStation] away and
  /// [predictionAge] old.
  static Duration spreadFor({
    required Duration timeToStation,
    Duration predictionAge = Duration.zero,
  }) {
    final toStation = timeToStation.isNegative ? Duration.zero : timeToStation;
    final age = predictionAge.isNegative ? Duration.zero : predictionAge;
    final base = Duration(
      microseconds: (toStation.inMicroseconds * spreadFraction).round(),
    );
    final clamped = base < minSpread
        ? minSpread
        : (base > maxSpread ? maxSpread : base);
    return clamped +
        Duration(microseconds: (age.inMicroseconds * ageWidening).round());
  }

  /// The earliest the bus is expected.
  final DateTime earliest;

  /// The prediction's own time.
  final DateTime expected;

  /// The latest the bus is expected.
  final DateTime latest;

  @override
  bool operator ==(Object other) =>
      other is EtaRange &&
      other.earliest == earliest &&
      other.expected == expected &&
      other.latest == latest;

  @override
  int get hashCode => Object.hash(earliest, expected, latest);

  @override
  String toString() => 'EtaRange($earliest, $expected, $latest)';
}
