/// Something worth telling a rider about one bus, beyond where it is.
///
/// A bus can have several at once, and more values may join, so hold flags
/// as a set.
enum VehicleFlag {
  /// The latest fix is older than [FlagThresholds.staleAfter].
  stale,

  /// The latest fix is too far from the route line to be on it, or the line
  /// has no stored shape to match against.
  offRoute,

  /// The trip ends at a stop ahead of the bus, at least
  /// [FlagThresholds.endsEarlyMinStops] before the end of its route, and
  /// not at a terminus of a scheduled variant (see `endsEarlyStopIndex`).
  endsEarly,

  /// The bus has not moved for a while: at least
  /// [FlagThresholds.stuckMinFixes] fixes spanning at least
  /// [FlagThresholds.stuckAfter], all within
  /// [FlagThresholds.stuckWithinMetres] of each other, until a fix is more
  /// than [FlagThresholds.stuckClearMetres] from where it stood. Shown only
  /// away from a stop or terminus (see `stuckAllowedAt`).
  stuck,
}

/// The thresholds the flag rules use, as configuration.
class FlagThresholds {
  /// Creates thresholds; every argument defaults to the documented value.
  const FlagThresholds({
    this.staleAfter = const Duration(seconds: 90),
    this.endsEarlyMinStops = 2,
    this.stuckMinFixes = 3,
    this.stuckAfter = const Duration(minutes: 2),
    this.stuckWithinMetres = 15,
    this.stuckClearMetres = 25,
    this.stuckStopClearanceMetres = 30,
    this.stuckEndClearanceMetres = 150,
    this.recentFixes = 40,
    this.recentWindow = const Duration(minutes: 5),
  });

  /// How old the latest fix may be before the bus is [VehicleFlag.stale].
  ///
  /// Default 90 s. Fixes arrive a median 44 s apart (p90 60 s) and are about
  /// 18 s old when first seen, so a fix older than this means the next one
  /// is overdue.
  final Duration staleAfter;

  /// How many of the route's stops must lie beyond a trip's last stop for
  /// the bus to be [VehicleFlag.endsEarly].
  ///
  /// Default 2: a trip that stops one short of the end changes too little
  /// for a rider to need a label.
  final int endsEarlyMinStops;

  /// How many fixes in a row must stand still for the bus to be
  /// [VehicleFlag.stuck].
  ///
  /// Default 3: two fixes agreeing can be a coincidence of GPS noise and a
  /// slow crawl; three a median 44 s apart cannot.
  final int stuckMinFixes;

  /// How long the still fixes must span, oldest to newest, for the bus to be
  /// [VehicleFlag.stuck].
  ///
  /// Default 2 min: longer than a normal stop's dwell or a red light, short
  /// enough to be worth telling a rider while it lasts. Provisional until a
  /// weekday capture is analysed.
  final Duration stuckAfter;

  /// How close every still fix must be to every other, in metres, for the
  /// bus to count as not moving.
  ///
  /// Default 15 m: wider than the scatter of a parked bus's fixes, narrower
  /// than a bus creeping forward in a queue for two minutes. Provisional.
  final double stuckWithinMetres;

  /// How far a fix must be from where a [VehicleFlag.stuck] bus stood (the
  /// centroid of its still fixes), in metres, to clear the flag.
  ///
  /// Default 25 m, more than [stuckWithinMetres], so GPS noise at the edge
  /// does not set and clear the flag on alternate fixes.
  final double stuckClearMetres;

  /// How close to a stop a bus may stand, in metres along the route, before
  /// it is not shown [VehicleFlag.stuck].
  ///
  /// Default 30 m: a bus standing at a stop is dwelling or waiting time,
  /// not stuck, and dwell is read from fixes within 20 m of a stop.
  final double stuckStopClearanceMetres;

  /// How close to either end of its route a bus may stand, in metres along
  /// the route, before it is not shown [VehicleFlag.stuck].
  ///
  /// Default 150 m: a bus at a terminus or on its stand waits there by
  /// timetable, and stands are often a little way past the last stop.
  final double stuckEndClearanceMetres;

  /// The most accepted fixes a `VehicleTracker` keeps to find a still run,
  /// a bound on memory only.
  ///
  /// Default 40: fixes come as often as every 11 s, so 40 covers
  /// [recentWindow] even for the most frequent reporters.
  final int recentFixes;

  /// How far back from its latest fix a `VehicleTracker` keeps fixes to
  /// find a still run.
  ///
  /// Default 5 min: comfortably more than [stuckAfter], so a run is found
  /// even with a missed fix or two.
  final Duration recentWindow;
}
