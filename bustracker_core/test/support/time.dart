/// A fixed origin so every test is independent of the wall clock.
final DateTime origin = DateTime.utc(2026, 12, 6, 10);

/// The time [seconds] after [origin].
DateTime at(num seconds) =>
    origin.add(Duration(microseconds: (seconds * 1e6).round()));
