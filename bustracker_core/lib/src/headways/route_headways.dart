/// The thresholds [lineSpeed] and [routeHeadways] use, as configuration.
///
/// All are provisional until a weekday capture is analysed.
class HeadwayThresholds {
  /// Creates thresholds; every argument defaults to the documented value.
  const HeadwayThresholds({
    this.bunchedWithinMetres = 250,
    this.bunchedAwayFromEndsMetres = 300,
    this.fallbackSpeed = 15 / 3.6,
    this.minSpeedSamples = 3,
    this.minSpeed = 2,
    this.maxSpeed = 8,
    this.bigGap = const Duration(minutes: 10),
    this.bigGapRatio = 2.0,
  });

  /// How close consecutive buses must be along the route, in metres, to be
  /// bunched.
  ///
  /// Default 250 m: about a minute apart at city speeds, so a rider sees
  /// them arrive together.
  final double bunchedWithinMetres;

  /// How far from the first and last stop a bus must be, in metres along
  /// the route, to count as bunched.
  ///
  /// Default 300 m: buses queue at a terminus and leave it close together
  /// by timetable, which is not bunching.
  final double bunchedAwayFromEndsMetres;

  /// The line speed to use, in metres per second, when fewer than
  /// [minSpeedSamples] buses report a speed.
  ///
  /// Default 15 km/h, a little above the 13 km/h median the feed showed on
  /// a quiet Sunday including dwell.
  final double fallbackSpeed;

  /// How many reported speeds [lineSpeed] needs before it trusts their
  /// median over [fallbackSpeed].
  ///
  /// Default 3: fewer is one bus's luck at the lights.
  final int minSpeedSamples;

  /// The lowest line speed [lineSpeed] gives, in metres per second.
  ///
  /// Default 2 m/s (7 km/h): below that a gap's time is dominated by buses
  /// that happen to be standing, not by the line's pace.
  final double minSpeed;

  /// The highest line speed [lineSpeed] gives, in metres per second.
  ///
  /// Default 8 m/s (29 km/h): faster than a London bus holds between
  /// stops, so a higher median is estimator noise.
  final double maxSpeed;

  /// The shortest gap between buses that is highlighted.
  ///
  /// Default 10 min: a shorter wait is not worth a warning.
  final Duration bigGap;

  /// How many times the lower median of a direction's gaps a gap must be
  /// to be highlighted.
  ///
  /// Default 2.0: a line that runs every 12 min should not have every gap
  /// highlighted, only the one where a bus is missing.
  final double bigGapRatio;
}

/// The speed to turn a gap's metres into time, in metres per second: the
/// median of [speeds], ignoring nulls, or [HeadwayThresholds.fallbackSpeed]
/// when fewer than [HeadwayThresholds.minSpeedSamples] are given; clamped
/// to [HeadwayThresholds.minSpeed] and [HeadwayThresholds.maxSpeed].
double lineSpeed(
  Iterable<double?> speeds, {
  HeadwayThresholds thresholds = const HeadwayThresholds(),
}) {
  final known = [
    for (final speed in speeds)
      if (speed != null && speed.isFinite) speed,
  ]..sort();
  final double speed;
  if (known.length < thresholds.minSpeedSamples || known.isEmpty) {
    speed = thresholds.fallbackSpeed;
  } else {
    final mid = known.length ~/ 2;
    speed = known.length.isOdd ? known[mid] : (known[mid - 1] + known[mid]) / 2;
  }
  return speed.clamp(thresholds.minSpeed, thresholds.maxSpeed);
}

/// One bus on a route direction, as [routeHeadways] takes it: its id, its
/// arc length [s] in metres along the direction's line, and whether it is
/// [moving] (neither stale nor stuck).
///
/// A bus off its route has no arc length and is left out.
typedef RouteBus = ({String id, double s, bool moving});

/// The space between two consecutive buses on a route direction.
class BusGap {
  /// Creates a gap from the bus [behindId] to the bus [aheadId].
  const BusGap({
    required this.behindId,
    required this.aheadId,
    required this.metres,
    required this.time,
    required this.midS,
    required this.bunched,
    required this.highlighted,
  });

  /// The id of the bus further back along the route.
  final String behindId;

  /// The id of the bus further along the route.
  final String aheadId;

  /// The distance between them along the route, in metres.
  final double metres;

  /// How long the bus behind takes to reach where the one ahead is, at the
  /// line speed: the wait a rider sees between them.
  final Duration time;

  /// The arc length halfway between them, where a label for the gap goes.
  final double midS;

  /// Whether these two buses are bunched, by the rule in [routeHeadways].
  final bool bunched;

  /// Whether the gap is at least [HeadwayThresholds.bigGap] and at least
  /// [HeadwayThresholds.bigGapRatio] times the lower median of the
  /// direction's gaps.
  final bool highlighted;

  @override
  String toString() =>
      'BusGap($behindId -> $aheadId, ${metres.round()} m, $time'
      '${bunched ? ', bunched' : ''}${highlighted ? ', highlighted' : ''})';
}

/// The gaps and bunching of the buses on one route direction, as
/// [routeHeadways] finds them.
class RouteHeadways {
  /// Creates the result of [routeHeadways].
  const RouteHeadways({
    required this.gaps,
    required this.bunched,
    required this.largestHighlighted,
  });

  /// The gaps between consecutive buses, from the start of the route.
  final List<BusGap> gaps;

  /// The ids of the buses that are bunched with the bus behind or ahead.
  final Set<String> bunched;

  /// The longest highlighted gap's time, or null when none is highlighted.
  final Duration? largestHighlighted;
}

/// The gaps between the [buses] on one route direction and which of them
/// are bunched, with [speed] (from [lineSpeed]) turning metres into time.
///
/// [firstStopS] and [lastStopS] are the arc lengths of the direction's
/// first and last stops.
///
/// Two consecutive buses are bunched when they are under
/// [HeadwayThresholds.bunchedWithinMetres] apart, both are moving, and both
/// are more than [HeadwayThresholds.bunchedAwayFromEndsMetres] from the
/// first and last stop. A stale bus still bounds gaps, so a gap may be
/// understated but is never invented.
///
/// Throws an [ArgumentError] if [speed] is not positive.
RouteHeadways routeHeadways(
  List<RouteBus> buses, {
  required double firstStopS,
  required double lastStopS,
  required double speed,
  HeadwayThresholds thresholds = const HeadwayThresholds(),
}) {
  if (!(speed > 0) || !speed.isFinite) {
    throw ArgumentError.value(speed, 'speed', 'must be positive');
  }
  final sorted = [...buses]..sort((a, b) => a.s.compareTo(b.s));
  bool awayFromEnds(RouteBus bus) =>
      (bus.s - firstStopS).abs() > thresholds.bunchedAwayFromEndsMetres &&
      (bus.s - lastStopS).abs() > thresholds.bunchedAwayFromEndsMetres;

  final spans =
      <({RouteBus behind, RouteBus ahead, double metres, bool bunched})>[];
  final bunched = <String>{};
  for (var i = 1; i < sorted.length; i++) {
    final behind = sorted[i - 1];
    final ahead = sorted[i];
    final metres = ahead.s - behind.s;
    final together =
        metres < thresholds.bunchedWithinMetres &&
        behind.moving &&
        ahead.moving &&
        awayFromEnds(behind) &&
        awayFromEnds(ahead);
    spans.add((
      behind: behind,
      ahead: ahead,
      metres: metres,
      bunched: together,
    ));
    if (together) {
      bunched
        ..add(behind.id)
        ..add(ahead.id);
    }
  }

  Duration timeOf(double metres) =>
      Duration(microseconds: (metres / speed * 1e6).round());
  final times = [for (final span in spans) timeOf(span.metres)];
  final ordered = [...times]..sort();
  final lowerMedian = ordered.isEmpty
      ? Duration.zero
      : ordered[(ordered.length - 1) ~/ 2];

  final gaps = <BusGap>[];
  Duration? largest;
  for (var i = 0; i < spans.length; i++) {
    final span = spans[i];
    final time = times[i];
    final highlighted =
        time >= thresholds.bigGap &&
        time >= lowerMedian * thresholds.bigGapRatio;
    if (highlighted && (largest == null || time > largest)) largest = time;
    gaps.add(
      BusGap(
        behindId: span.behind.id,
        aheadId: span.ahead.id,
        metres: span.metres,
        time: time,
        midS: (span.behind.s + span.ahead.s) / 2,
        bunched: span.bunched,
        highlighted: highlighted,
      ),
    );
  }
  return RouteHeadways(
    gaps: gaps,
    bunched: bunched,
    largestHighlighted: largest,
  );
}
