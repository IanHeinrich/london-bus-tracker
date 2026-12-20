import 'dart:math' as math;

import 'package:bustracker_core/src/display/clock_skew.dart';
import 'package:bustracker_core/src/display/monotonic_clock.dart';
import 'package:test/test.dart';

import 'display_test_support.dart';

/// The server is this far ahead of the device in every test.
const Duration trueOffset = Duration(milliseconds: 3700);

/// A network delay: 40 ms plus an exponential tail with a 150 ms mean.
Duration jitter(math.Random random) => Duration(
  milliseconds: 40 + (-150 * math.log(1 - random.nextDouble())).round(),
);

/// Has [skew] observe a message sent [delay] before [device] by the
/// device's clock.
void receive(ClockSkew skew, DateTime device, Duration delay) =>
    skew.observe(device.add(trueOffset).subtract(delay), device);

void main() {
  test('converges on the offset through jittery delay, never jumping', () {
    final random = math.Random(7);
    var elapsed = Duration.zero;
    final clock = MonotonicClock.withSource(
      anchor: origin,
      elapsed: () => elapsed,
    );
    final skew = ClockSkew();
    final delays = <Duration>[];
    DateTime? lastServer;
    for (var poll = 1; poll <= 40; poll++) {
      elapsed = Duration(seconds: poll * 15);
      final delay = jitter(random);
      delays.add(delay);
      receive(skew, clock.now(), delay);
      // Server time read every tenth of a second until the next message.
      for (var f = 0; f < 150; f++) {
        elapsed = Duration(milliseconds: poll * 15000 + f * 100);
        final server = skew.toServerTime(clock.now());
        if (lastServer != null) {
          expect(server.isBefore(lastServer), isFalse, reason: 'poll $poll');
        }
        lastServer = server;
      }
    }
    // The estimate is the least-delayed message in the 2-minute window.
    final window = delays.sublist(delays.length - 9);
    final floor = window.reduce((a, b) => a < b ? a : b);
    expect(skew.offset, trueOffset - floor);
    expect((skew.offset - trueOffset).abs(), lessThan(150.ms));
    expect(skew.offsetAt(at(40 * 15 + 60)), skew.offset);
  });

  test('a late message changes nothing', () {
    final random = math.Random(11);
    final skew = ClockSkew();
    // Delays of the on-time messages, by poll.
    final onTime = <int, Duration>{};
    for (var poll = 1; poll <= 30; poll++) {
      final late = poll % 5 == 0;
      final delay = late ? Duration(seconds: 3 + poll % 7) : jitter(random);
      if (!late) onTime[poll] = delay;
      receive(skew, at(poll * 15), delay);
      // The 2-minute window holds this poll and the eight before it.
      final inWindow = [
        for (final MapEntry(:key, :value) in onTime.entries)
          if (key >= poll - 8) value,
      ];
      final floor = inWindow.reduce((a, b) => a < b ? a : b);
      expect(skew.offset, trueOffset - floor, reason: 'poll $poll');
    }
  });

  test('a 25 s stall delivering two late deltas moves server time on '
      'steadily, never back', () {
    final skew = ClockSkew();
    for (var poll = 1; poll <= 6; poll++) {
      receive(skew, at(poll * 15), 80.ms);
    }
    final applied = skew.offsetAt(at(90));
    // Deltas sent at 105 s and 120 s by device time arrive together at
    // 130 s, 25 s and 10 s late; then the stream recovers.
    skew
      ..observe(at(105).add(trueOffset), at(130))
      ..observe(at(120).add(trueOffset), at(130.01));
    receive(skew, at(135), 80.ms);
    receive(skew, at(150), 80.ms);

    DateTime? lastServer;
    for (var ms = 90000; ms <= 160000; ms += 16) {
      final device = at(ms / 1000);
      expect(skew.offsetAt(device), applied, reason: 'at $ms ms');
      final server = skew.toServerTime(device);
      if (lastServer != null) expect(server.isBefore(lastServer), isFalse);
      lastServer = server;
    }
  });

  test('a better estimate slews in fast, a worse one slews in slowly', () {
    final skew = ClockSkew();
    receive(skew, at(15), 500.ms);
    receive(skew, at(30), 100.ms);
    expect(skew.offset, trueOffset - 100.ms);
    // Up 400 ms at 0.1 s/s takes 4 s.
    expect(skew.offsetAt(at(30)), trueOffset - 500.ms);
    expect(skew.offsetAt(at(32)), trueOffset - 300.ms);
    expect(skew.offsetAt(at(34)), trueOffset - 100.ms);

    for (var poll = 3; poll <= 11; poll++) {
      receive(skew, at(poll * 15), 300.ms);
    }
    // At 165 s the 100 ms sample from 30 s ages out of the 2-minute
    // window: down 200 ms at 0.01 s/s takes 20 s.
    expect(skew.offset, trueOffset - 300.ms);
    expect(skew.offsetAt(at(165)), trueOffset - 100.ms);
    expect(skew.offsetAt(at(175)), trueOffset - 200.ms);
    expect(skew.offsetAt(at(185)), trueOffset - 300.ms);
  });

  test('a clock that stopped while the page was frozen is caught up at '
      'once', () {
    final skew = ClockSkew();
    receive(skew, at(15), 100.ms);
    // The device clock stood still for ten minutes while the server's ran:
    // the next message, at device time 30 s, was sent 10 min 15 s later
    // by the server's clock than the first.
    const asleep = Duration(minutes: 10);
    skew.observe(at(30).add(trueOffset + asleep).subtract(100.ms), at(30));
    expect(skew.offsetAt(at(30)), trueOffset + asleep - 100.ms);

    // A sample only seconds better than the estimate still slews.
    final caughtUp = skew.offset;
    skew.observe(at(45).add(trueOffset + asleep + 4000.ms), at(45));
    expect(skew.offsetAt(at(45)), caughtUp);
    expect(skew.offsetAt(at(46)), caughtUp + 100.ms);
  });

  test('a device time before the previous one is ignored', () {
    final skew = ClockSkew();
    receive(skew, at(30), 80.ms);
    receive(skew, at(15), Duration.zero);
    expect(skew.offset, trueOffset - 80.ms);
  });
}

extension on int {
  Duration get ms => Duration(milliseconds: this);
}
