import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/display/display_tuning.dart';
import 'package:test/test.dart';

import 'display_test_support.dart';

void main() {
  group('stops', () {
    /// A track working to [tuning] that took `onRoute(seconds, s, v)` with
    /// [stops] on [eastRoute]. At the default 1.3 times, v 10 m/s moves at
    /// 13 m/s, and the default 3 s ease covers 19.5 m each way, putting the
    /// eased bus 4.875 m (13·1.5/4) from the unsmoothed model mid-window.
    DisplayTrack stopTrack(
      num seconds,
      double s,
      double v,
      List<double> stops, {
      DisplayTuning tuning = const DisplayTuning(),
    }) => DisplayTrack(
      tuning: tuning,
    )..update(onRoute(seconds, s, v), route: eastRoute, stops: stops);

    /// The speed at each 10 ms sample of [track] from [from] to [to] seconds
    /// after [origin], from the change in `s` over each sample.
    List<double> speeds(DisplayTrack track, num from, num to) {
      final count = ((to - from) * 100).round();
      final s = [
        for (var i = 0; i <= count; i++) track.stateAt(at(from + i / 100)).s!,
      ];
      return [for (var i = 1; i < s.length; i++) (s[i] - s[i - 1]) * 100];
    }

    /// Expects [speeds] never to be negative or NaN, and never to change by
    /// more than [epsilon] m/s from one 10 ms sample to the next.
    void expectContinuous(List<double> speeds, {double epsilon = 0.1}) {
      for (var i = 0; i < speeds.length; i++) {
        expect(speeds[i].isNaN, isFalse);
        expect(speeds[i], greaterThanOrEqualTo(0), reason: 'sample $i');
        if (i > 0) {
          final jump = (speeds[i] - speeds[i - 1]).abs();
          expect(jump, lessThanOrEqualTo(epsilon), reason: 'sample $i');
        }
      }
    }

    test('without stops, or with none, nothing changes', () {
      // A speed factor that would show if it were applied.
      const tuning = DisplayTuning(movingSpeedFactor: 2);
      final plain = DisplayTrack(tuning: tuning);
      final empty = DisplayTrack(tuning: tuning);
      final updates = [
        onRoute(0, 1000, 10),
        onRoute(15, 1230, 10),
        onRoute(30, 1300, 4),
        onRoute(45, 1330, 0),
      ];
      for (var i = 0; i < updates.length; i++) {
        plain.update(updates[i], route: eastRoute);
        empty.update(updates[i], route: eastRoute, stops: const []);
        final a = frames(plain, i * 15, i * 15 + 15);
        final b = frames(empty, i * 15, i * 15 + 15);
        for (var k = 0; k < a.length; k++) {
          expect(b[k].s, a[k].s);
          expect(b[k].isAnimating, a[k].isAnimating);
          expect(b[k].opacity, a[k].opacity);
        }
      }
      final unscaled = DisplayTrack(tuning: tuning)
        ..update(onRoute(0, 1000, 10), route: eastRoute);
      expect(unscaled.stateAt(at(30)).s, closeTo(1300, 1e-3));
    });

    test('pauses at the next stop for the dwell, then moves on', () {
      // Unsmoothed, it arrives at 10 s and leaves at 25 s; eased, it slows
      // from 8.5 s to 11.5 s and speeds up from 23.5 s to 26.5 s.
      final track = stopTrack(0, 1000, 10, [900, 1130, 2000]);
      expect(track.stateAt(at(5)).s, closeTo(1065, 1e-3));
      expect(track.stateAt(at(8.5)).s, closeTo(1130 - 19.5, 1e-3));
      expect(track.stateAt(at(10)).s, closeTo(1130 - 4.875, 1e-3));
      expect(track.stateAt(at(11.5)).s, 1130);
      final paused = track.stateAt(at(20));
      expect(paused.s, 1130);
      expect(paused.isAnimating, isTrue, reason: 'it moves again later');
      expect(track.stateAt(at(23.5)).s, 1130);
      expect(track.stateAt(at(25)).s, closeTo(1130 + 4.875, 1e-3));
      expect(track.stateAt(at(26.5)).s, closeTo(1130 + 19.5, 1e-3));
      expect(track.stateAt(at(30)).s, closeTo(1195, 1e-3));
    });

    for (final (name, stop, expected) in [
      // First drawn 10 s after its fix, 5 s of the dwell left, easing away
      // from 13.5 s.
      (
        '10 m past a stop pauses for what is left of the dwell',
        990.0,
        {10: 1000.0, 13.5: 1000.0, 15: 1004.875, 20: 1065.0},
      ),
      (
        '15 m short of a stop holds where it is, not at the stop, and does '
            'not pause there again',
        1015.0,
        {13.5: 1000.0, 20: 1065.0},
      ),
      // The stop is 2 s away, so it slows over 2 s, not 3 s.
      (
        '26 m short of a stop is not at it: it runs on and pauses there',
        1026.0,
        {1: 1013.0, 3: 1026.0, 15.5: 1026.0, 20: 1026.0 + 13 * 3},
      ),
    ]) {
      test(name, () {
        final track = stopTrack(0, 1000, 10, [stop, 1500]);
        for (final MapEntry(key: t, value: s) in expected.entries) {
          expect(track.stateAt(at(t)).s, closeTo(s, 1e-3), reason: 'at $t s');
        }
      });
    }

    test('pauses at each of several stops within the horizon', () {
      final track = stopTrack(0, 1000, 10, [1130, 1260, 1390, 4000]);
      // Unsmoothed: arrives at 10, 35 and 60 s, leaves at 25, 50 and 75 s.
      // Sampled outside the 1.5 s either side of each.
      final expected = {
        5: 1065.0,
        11.5: 1130.0,
        23: 1130.0,
        30: 1195.0,
        40: 1260.0,
        48: 1260.0,
        55: 1325.0,
        62: 1390.0,
        73: 1390.0,
        120: 1390.0 + 13 * 45,
      };
      for (final MapEntry(key: t, value: s) in expected.entries) {
        expect(track.stateAt(at(t)).s, closeTo(s, 1e-3), reason: 'at $t s');
      }
      final held = track.stateAt(at(200));
      expect(held.s, closeTo(1975, 1e-3));
      expect(held.pastHorizon, isTrue);
      expect(held.isAnimating, isFalse);
    });

    test('a pause running past the horizon holds at the stop', () {
      final track = stopTrack(0, 1000, 10, [1000 + 13 * 110]);
      expect(track.stateAt(at(115)).s, closeTo(2430, 1e-3));
      final held = track.stateAt(at(300));
      expect(held.s, closeTo(2430, 1e-3));
      expect(held.pastHorizon, isTrue);
    });

    test('stops at the end of the line', () {
      final length = eastLine.length;
      final track = stopTrack(0, length - 100, 10, [length - 50])
        ..stateAt(at(0));
      expect(track.stateAt(at(10)).s, closeTo(length - 50, 1e-3));
      final end = track.stateAt(at(30));
      expect(end.s, length);
      expect(end.isAnimating, isFalse);

      // A last stop at the very end: arriving there is the end.
      final last = stopTrack(0, length - 100, 10, [length])..stateAt(at(0));
      final arrived = last.stateAt(at(10));
      expect(arrived.s, length);
      expect(arrived.isAnimating, isFalse);
    });

    test('a stopped bus stays put', () {
      final track = stopTrack(0, 1000, 0, [1100])..stateAt(at(0));
      final state = track.stateAt(at(60));
      expect(state.s, 1000);
      expect(state.isAnimating, isFalse);
    });

    test('eases into a trajectory paused at a stop, never backwards', () {
      final track = runningTrack(1000, 10);
      // 25 m ahead of the drawn 1150 m, reaching a stop at 1200 m at
      // 16.92 s and pausing there until 31.92 s.
      track.update(
        onRoute(15, 1175, 10),
        route: eastRoute,
        stops: const [1200, 3000],
      );
      final states = frames(track, 15, 34);
      expectNoFade(states);
      expect(states.first.s, closeTo(1150, 1e-3));
      for (final step in steps(states)) {
        expect(step.isNaN, isFalse);
        expect(step, inInclusiveRange(0, 1.5));
      }
      // The stop is 1.92 s away, so the target slows over that, standing
      // from 17.88 s; it starts away at 30.42 s.
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        if (t >= 17.9 && t <= 30.4) expect(states[i].s, 1200);
      }
      // No jump in speed beyond the blend's own: catching up 50 m from
      // 10 m/s to nearly a stand in 2.5 s decelerates at up to 40 m/s².
      final frameSpeeds = [for (final step in steps(states)) step / frame];
      expect(frameSpeeds.first, closeTo(10, 0.5));
      for (var i = 1; i < frameSpeeds.length; i++) {
        final jump = (frameSpeeds[i] - frameSpeeds[i - 1]).abs();
        expect(jump, lessThan(0.75), reason: 'frame $i');
      }
      expect(
        states.last.s,
        closeTo(1200 + 13 * (34 - 15 - 25 / 13 - 15), 1e-3),
      );
    });

    test('eases from a paused bus into a moving trajectory', () {
      final track = stopTrack(0, 1000, 10, [1000, 3000]);
      frames(track, 0, 10);
      expect(track.stateAt(at(10)).s, 1000);
      // Moving 40 m ahead, clear of the stop.
      track.update(
        onRoute(10, 1040, 10),
        route: eastRoute,
        stops: const [1000, 3000],
      );
      final states = frames(track, 10, 14);
      expectNoFade(states);
      final speeds = [for (final step in steps(states)) step / frame];
      expect(speeds.first, lessThan(1), reason: 'starts from standstill');
      for (var i = 1; i < speeds.length; i++) {
        expect(speeds[i].isNaN, isFalse);
        expect(speeds[i], greaterThanOrEqualTo(0));
      }
      expect(states.last.s, closeTo(1040 + 13 * 4, 1e-3));
    });

    test('without stops, a target that passes the bus in 3 s holds', () {
      final track = runningTrack(1000, 10);
      // 30 m behind the drawn 1150 m.
      track.update(onRoute(15, 1120, 10), route: eastRoute);
      expectNoFade(frames(track, 15, 20));
    });

    test('a pause that makes the same target pass in 17 s fades', () {
      final track = runningTrack(1000, 10);
      // 30 m behind again, but pausing at 1130 m.
      track.update(
        onRoute(15, 1120, 10),
        route: eastRoute,
        stops: const [1130],
      );
      expectFade(frames(track, 15, 17));
    });

    test('the faster moving speed between stops shortens a hold', () {
      final track = runningTrack(1000, 10);
      // 50 m behind the drawn 1150 m, at 13 m/s.
      track.update(
        onRoute(15, 1100, 10),
        route: eastRoute,
        stops: const [3000],
      );
      final states = frames(track, 15, 22);
      expectNoFade(states);
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        if (t <= 18.4) expect(states[i].s, 1150, reason: 'held at $t s');
        if (t >= 19.3) {
          expect(states[i].s, closeTo(1100 + 13 * (t - 15), 1e-3));
        }
      }
    });

    test('speed is continuous through a stop', () {
      final track = stopTrack(0, 1000, 10, [1130, 2000])..stateAt(at(0));
      final eased = speeds(track, 0, 40);
      expectContinuous(eased);
      expect(eased.reduce(math.max), closeTo(13, 0.01));
      // Stands still between the ends of the two eases.
      for (var i = 1150; i < 2350; i++) {
        expect(eased[i], 0, reason: 'sample $i');
      }

      // Without easing the speed jumps.
      final abrupt = stopTrack(
        0,
        1000,
        10,
        [1130, 2000],
        tuning: const DisplayTuning(stopEase: Duration.zero),
      )..stateAt(at(0));
      final jumps = speeds(abrupt, 0, 40);
      final biggest = [
        for (var i = 1; i < jumps.length; i++) (jumps[i] - jumps[i - 1]).abs(),
      ].reduce(math.max);
      expect(biggest, greaterThan(5));
    });

    test('speed stays continuous with stops 20 m apart', () {
      // Each ease is cut to 0.77 s.
      final track = stopTrack(0, 1000, 10, [1030, 1050, 1070, 2000])
        ..stateAt(at(0));
      expectContinuous(speeds(track, 0, 60), epsilon: 0.15);
      expect(track.stateAt(at(60)).s, greaterThan(1070));
    });

    test('speed stays continuous with a dwell shorter than the ease', () {
      // Each ease is cut to the dwell.
      DisplayTrack track() => stopTrack(
        0,
        1000,
        10,
        [1130, 1260],
        tuning: const DisplayTuning(stopDwell: Duration(seconds: 2)),
      )..stateAt(at(0));
      expectContinuous(speeds(track(), 0, 30));
      // Unsmoothed it arrives at 10 s, leaves at 12 s and reaches the next
      // stop at 22 s; eased, it agrees with that outside each ease.
      expect(track().stateAt(at(17)).s, closeTo(1130 + 13 * 5, 1e-3));
    });

    test('a stop listed twice pauses once, with both eases', () {
      DisplayTrack track() =>
          stopTrack(0, 1000, 10, [1130, 1130, 2000])..stateAt(at(0));
      expectContinuous(speeds(track(), 0, 40));
      expect(track().stateAt(at(30)).s, closeTo(1195, 1e-3));
    });

    test('keeps the unsmoothed timing outside each ease', () {
      final eased = stopTrack(0, 1000, 10, [1130, 1260, 1390, 4000]);
      final abrupt = stopTrack(
        0,
        1000,
        10,
        [1130, 1260, 1390, 4000],
        tuning: const DisplayTuning(stopEase: Duration.zero),
      );
      // Corners at 10, 25, 35, 50, 60 and 75 s.
      const corners = [10, 25, 35, 50, 60, 75];
      for (var i = 0; i <= 1200; i++) {
        final t = i / 10;
        final a = eased.stateAt(at(t)).s!;
        final b = abrupt.stateAt(at(t)).s!;
        final inWindow = corners.any((c) => (t - c).abs() < 1.5);
        if (inWindow) {
          expect((a - b).abs(), lessThanOrEqualTo(4.875 + 1e-6));
        } else {
          expect(a, closeTo(b, 1e-6), reason: 'at $t s');
        }
      }
    });

    group('a bus held 16 m ahead of a target speeding away from a stop', () {
      // The target stands at a stop until 19 s and speeds up from 17.5 s: it
      // passes the bus, drawn at 1150 m, 5.22 s after its fix, while still
      // speeding up.
      DisplayTrack held(Duration maxHold) {
        final track = DisplayTrack(
          tuning: DisplayTuning(
            stopDwell: const Duration(seconds: 4),
            maxHold: maxHold,
          ),
        )..update(onRoute(0, 1000, 10), route: eastRoute);
        frames(track, 0, 15);
        return track..update(
          onRoute(15, 1134, 10),
          route: eastRoute,
          stops: const [1134, 3000],
        );
      }

      test('waits for it, given long enough', () {
        final track = held(const Duration(milliseconds: 5300));
        expectNoFade(frames(track, 15, 25));
      });

      test('fades, given less', () {
        final track = held(const Duration(milliseconds: 5100));
        expectFade(frames(track, 15, 17));
      });
    });

    group('a bus held 30 m ahead of a target slowing for a stop', () {
      // The stop is 5 m past the bus, drawn at 1150 m: the target passes the
      // bus 4.74 s after its fix, where without easing it would be 4.62 s.
      DisplayTrack held(Duration maxHold) {
        final track = DisplayTrack(tuning: DisplayTuning(maxHold: maxHold))
          ..update(onRoute(0, 1000, 10), route: eastRoute);
        frames(track, 0, 15);
        return track..update(
          onRoute(15, 1120, 5),
          route: eastRoute,
          stops: const [1155, 3000],
        );
      }

      test('waits for it, given long enough', () {
        final track = held(const Duration(milliseconds: 4800));
        expectNoFade(frames(track, 15, 25));
      });

      test('fades, given less', () {
        final track = held(const Duration(milliseconds: 4680));
        expectFade(frames(track, 15, 17));
      });
    });
  });
}
