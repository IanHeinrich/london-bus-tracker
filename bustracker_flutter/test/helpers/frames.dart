import 'package:flutter_test/flutter_test.dart';

import 'fake_clock.dart';

/// The step to [advance] long waits in, where the screen changes by the
/// second.
const second = Duration(seconds: 1);

/// Advances the device clock by exactly [by], pumping a frame every [step]
/// and a last, shorter one for any remainder, so timers and animations run
/// as they would across that time.
Future<void> advance(
  WidgetTester tester,
  FakeClock clock,
  Duration by, {
  Duration step = const Duration(milliseconds: 100),
}) async {
  var left = by;
  while (left > Duration.zero) {
    final next = left < step ? left : step;
    clock.advance(next);
    await tester.pump(next);
    left -= next;
  }
}
