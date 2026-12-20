/// A test's clock, moved by hand.
class FakeClock {
  FakeClock(this.now);

  DateTime now;

  /// Thrown, once, by the next [call], to stand in for something going
  /// wrong mid-way through the server's work.
  Object? failNext;

  DateTime call() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
    return now;
  }

  void advance(Duration by) => now = now.add(by);
}
