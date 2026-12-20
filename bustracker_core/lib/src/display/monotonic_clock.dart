/// A device clock that never runs backwards: [DateTime.now] read once, plus
/// a [Stopwatch]'s elapsed time.
///
/// [ClockSkew] and [DisplayTrack] callers must read device time from one of
/// these, never from [DateTime.now], which jumps when the device clock is
/// set or synced. A stopwatch may not count time the device is asleep, so
/// make a new clock (and reset the [ClockSkew]) when the app comes back to
/// the foreground.
class MonotonicClock {
  /// A clock anchored at [DateTime.now], in UTC, counting a new stopwatch.
  factory MonotonicClock() {
    final stopwatch = Stopwatch()..start();
    return MonotonicClock.withSource(
      anchor: DateTime.now().toUtc(),
      elapsed: () => stopwatch.elapsed,
    );
  }

  /// A clock reading [anchor] plus [elapsed]; tests pass a fake [elapsed].
  /// [elapsed] must never decrease.
  MonotonicClock.withSource({
    required this.anchor,
    required Duration Function() elapsed,
  }) : _elapsed = elapsed;

  /// The device time at which [now] read zero elapsed.
  final DateTime anchor;

  final Duration Function() _elapsed;

  /// The current device time.
  DateTime now() => anchor.add(_elapsed());
}
