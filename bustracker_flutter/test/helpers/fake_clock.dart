import 'dart:math' as math;

import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;

/// The device clock at the app's edge: stands still until [advance]d.
class FakeClock {
  FakeClock({DateTime? start}) : start = start ?? DateTime.utc(2026, 12, 6, 12);

  /// The device time when the test began.
  final DateTime start;

  Duration _elapsed = Duration.zero;

  /// Time the device spent asleep, which its stopwatches did not count.
  Duration _slept = Duration.zero;

  /// How far the device's own clock is ahead of true time.
  Duration deviceOffset = Duration.zero;

  /// True time now, which the fake server stamps its messages with.
  DateTime get now => start.add(_elapsed + _slept);

  void advance(Duration by) => _elapsed += by;

  /// Moves true time on by [by] while the device sleeps, as a phone that
  /// froze the page does: the monotonic clocks already made do not count
  /// it.
  void sleep(Duration by) => _slept += by;

  /// A monotonic clock reading the device clock as it is when made, as the
  /// app makes on start and on each return to the foreground.
  MonotonicClock monotonic() {
    final anchor = now.add(deviceOffset);
    final from = _elapsed;
    return MonotonicClock.withSource(
      anchor: anchor,
      elapsed: () => _elapsed - from,
    );
  }
}

/// Randomness at the app's edge, always answering [value].
class FakeRandom implements math.Random {
  FakeRandom([this.value = 0.5]);

  final double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => value >= 0.5;

  @override
  int nextInt(int max) => (value * max).floor();
}
