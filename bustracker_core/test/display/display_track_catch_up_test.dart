import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_state.dart';
import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:test/test.dart';

import 'display_test_support.dart';

void main() {
  group('catch-up slides', () {
    final pulse = secondsOf(tuning.recalibrationPulse);

    /// The seconds a catch-up over [metres] takes.
    double slideSeconds(double metres) {
      final longest = secondsOf(tuning.catchUpMax);
      return math.min(
        longest,
        math.max(
          secondsOf(tuning.catchUpMin),
          longest * math.sqrt(metres / tuning.catchUpMetresForMax),
        ),
      );
    }

    /// The index of the first of [states] not catching up.
    int landingIndex(List<DisplayState> states) =>
        states.indexWhere((state) => !state.catchingUp);

    test('a correction 800 m ahead slides along the line onto the '
        'trajectory', () {
      final track = runningTrack(1000, 10);
      // 800 m ahead of the drawn 1150 m.
      track.update(onRoute(15, 1950, 10), route: eastRoute);
      final states = frames(track, 15, 18);
      expectNoFade(states);
      expect(states.first.s, closeTo(1150, 1e-3));
      expect(states.first.catchingUp, isTrue);
      final landing = landingIndex(states);
      final seconds = landing * frame;
      expect(seconds, inInclusiveRange(0.6, 1.5));
      expect(seconds, closeTo(slideSeconds(800), frame));
      for (final step in steps(states)) {
        expect(step, greaterThanOrEqualTo(0));
      }
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final target = 1950 + 10 * (t - 15);
        if (i < landing) {
          expect(states[i].s, lessThan(target), reason: 'at $t s');
        } else {
          expect(states[i].s, closeTo(target, 1e-3), reason: 'at $t s');
          expect(states[i].catchingUp, isFalse);
        }
      }

      // The speed carries on into the trajectory's 10 m/s as it lands:
      // sampled 10 µs apart either side of the end of the slide.
      final fine = runningTrack(1000, 10)
        ..update(onRoute(15, 1950, 10), route: eastRoute)
        ..stateAt(at(15));
      final end = at(15).add(
        Duration(microseconds: (slideSeconds(800) * 1e6).round()),
      );
      final samples = [
        for (var k = -3; k <= 3; k++)
          fine.stateAt(end.add(Duration(microseconds: 10 * k))),
      ];
      final speeds = [
        for (var k = 1; k < samples.length; k++)
          (samples[k].s! - samples[k - 1].s!) * 1e5,
      ];
      expect(samples[2].catchingUp, isTrue);
      expect(samples[3].catchingUp, isFalse);
      for (final speed in speeds) {
        expect(speed, closeTo(10, 0.5));
      }
    });

    test('a correction 400 m behind slides back along the line', () {
      final track = runningTrack(2000, 10);
      // 400 m behind the drawn 2150 m: 0.6 s, the shortest slide.
      track.update(onRoute(15, 1750, 10), route: eastRoute);
      final states = frames(track, 15, 17);
      expectNoFade(states);
      expect(states.first.s, closeTo(2150, 1e-3));
      final landing = landingIndex(states);
      expect(landing * frame, closeTo(0.6, frame));
      final moved = steps(states);
      for (var i = 0; i < landing - 1; i++) {
        expect(moved[i], lessThan(0), reason: 'frame ${i + 1}');
      }
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final target = 1750 + 10 * (t - 15);
        expect(states[i].s, greaterThan(target - 0.05), reason: 'at $t s');
        if (i >= landing) expect(states[i].s, closeTo(target, 1e-3));
      }
      expect(states[landing ~/ 2].s, lessThan(2000));
    });

    for (final (way, start, s) in [
      ('behind', 2000.0, 1700.0),
      ('ahead', 1000.0, 1800.0),
    ]) {
      test('just past the threshold $way, slides', () {
        final track = runningTrack(start, 10);
        track.update(onRoute(15, s, 10), route: eastRoute);
        final states = frames(track, 15, 17);
        expectNoFade(states);
        expect(states.first.catchingUp, isTrue);
        expect(states.last.s, closeTo(s + 20, 1e-3));
      });
    }

    test('a correction past 3 km takes no longer than catchUpMax', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 4650, 10), route: eastRoute);
      final states = frames(track, 15, 18);
      expectNoFade(states);
      expect(
        landingIndex(states) * frame,
        closeTo(secondsOf(tuning.catchUpMax), frame),
      );
      expect(states.last.s, closeTo(4650 + 30, 1e-3));
    });

    test('follows the shape of the line', () {
      // East 1 km, then north 2 km.
      final bent = SimplifiedRoute.identity(
        lineThrough([(0, 0), (1000, 0), (1000, 2000)]),
      );
      final track = DisplayTrack()..update(onRoute(0, 500, 10), route: bent);
      frames(track, 0, 15);
      track.update(onRoute(15, 1650, 10), route: bent);
      final states = frames(track, 15, 17);
      expect(states.first.catchingUp, isTrue);
      var turned = false;
      for (final state in states) {
        final onLine = bent.line.pointAt(state.s!);
        expect(distanceMetres(state.position, onLine), lessThan(0.01));
        expect(state.headingDegrees, closeTo(state.s! < 1000 ? 90 : 0, 0.01));
        if (state.catchingUp && state.s! > 1000) turned = true;
      }
      expect(turned, isTrue, reason: 'rounds the corner while sliding');
    });

    const stops = [1300.0, 1500.0, 1700.0, 1900.0, 2200.0, 3000.0];

    test('passes stops without pausing, then the stop-aware trajectory '
        'resumes', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 1950, 10), route: eastRoute, stops: stops);
      final states = frames(track, 15, 50);
      expectNoFade(states);
      final landing = landingIndex(states);
      final moved = steps(states);
      for (var i = 0; i < landing; i++) {
        expect(moved[i], greaterThan(0), reason: 'frame ${i + 1}');
      }
      for (final step in moved) {
        expect(step, greaterThanOrEqualTo(0));
      }
      // The same trajectory, drawn on its own.
      final reference = DisplayTrack()
        ..update(onRoute(15, 1950, 10), route: eastRoute, stops: stops);
      for (var i = landing; i < states.length; i++) {
        final t = timeOf(15, i);
        expect(
          states[i].s,
          closeTo(reference.stateAt(at(t)).s!, 1e-3),
          reason: 'at $t s',
        );
      }
      // It pauses at 2200 m: 250 m at 13 m/s is 19.2 s, then 15 s there.
      final paused = states[((40 - 15) / frame).round()];
      expect(paused.s, 2200);
      expect(paused.isAnimating, isTrue);
    });

    test('onto a bus standing at a stop lands at rest, then waits out the '
        'dwell there', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 1900, 10), route: eastRoute, stops: stops);
      final states = frames(track, 15, 28);
      expectNoFade(states);
      for (final step in steps(states)) {
        expect(step, greaterThanOrEqualTo(0));
      }
      expect(states[landingIndex(states)].s, 1900);
      expect(states.last.s, 1900);
      expect(track.stateAt(at(40)).s, greaterThan(1900));
    });

    test('a pulse runs as a slide lands', () {
      final track = runningTrack(1000, 10);
      // Ahead and standing still, so only the pulse animates.
      track.update(onRoute(15, 1950, 0), route: eastRoute);
      final states = frames(track, 15, 17);
      final landing = landingIndex(states);
      for (var i = 0; i < states.length; i++) {
        final since = timeOf(15, i) - 15 - slideSeconds(800);
        final recalibration = states[i].recalibration;
        if (i < landing) {
          expect(recalibration, isNull);
          expect(states[i].isAnimating, isTrue);
        } else if (since < pulse - 1e-6) {
          expect(recalibration, closeTo(since / pulse, 1e-4));
          expect(states[i].isAnimating, isTrue);
          expect(states[i].s, 1950);
        } else if (since > pulse + 1e-6) {
          expect(recalibration, isNull);
          expect(states[i].isAnimating, isFalse);
        }
      }
    });

    test('a pulse runs for a small correction after a 120 s gap', () {
      final track = runningTrack(1000, 10, seconds: 130);
      // Held at its 120 s horizon, 2200 m, until a fix recorded 120 s after
      // the last puts it 50 m ahead.
      track.update(onRoute(120, 2150, 10), route: eastRoute);
      final states = frames(track, 130, 133);
      expectNoFade(states);
      expect(states.first.catchingUp, isFalse);
      expect(states.first.recalibration, 0);
      expect(track.stateAt(at(134)).recalibration, isNull);
      for (var i = 0; i < states.length; i++) {
        final since = timeOf(130, i) - 130;
        if (since < pulse - 1e-6) {
          expect(states[i].recalibration, closeTo(since / pulse, 1e-4));
        } else if (since > pulse + 1e-6) {
          expect(states[i].recalibration, isNull);
        }
        expect(states[i].catchingUp, isFalse);
      }

      // After a gap, a large correction pulses once, as it lands.
      final far = runningTrack(1000, 10, seconds: 130);
      far.update(onRoute(120, 3000, 10), route: eastRoute);
      final sliding = frames(far, 130, 133);
      final landing = landingIndex(sliding);
      expect(landing, greaterThan(0));
      for (var i = 0; i < landing; i++) {
        expect(sliding[i].recalibration, isNull);
      }
      expect(sliding[landing].recalibration, lessThan(frame / pulse));
    });

    test('a slide back that interrupts a slide forward never moves '
        'forward', () {
      final track = runningTrack(1000, 10);
      // 1 km ahead of the drawn 1150 m: 0.87 s at up to about 1.7 km/s.
      track.update(onRoute(15, 2150, 10), route: eastRoute);
      final forward = frames(track, 15, 15.3);
      expect(forward.last.catchingUp, isTrue);
      final drawn = forward.last.s!;
      // 350 m behind where it is drawn, mid-slide.
      track.update(onRoute(15.3, drawn - 350, 10), route: eastRoute);
      final back = frames(track, 15.3 + frame, 17);
      expectNoFade(back);
      expect(back.first.catchingUp, isTrue);
      final start = back.first.s!;
      final landing = landingIndex(back);
      expect(landing, greaterThan(0));
      final moved = steps(back);
      for (var i = 0; i < landing - 1; i++) {
        expect(moved[i], lessThan(0), reason: 'frame ${i + 1}');
      }
      for (var i = 0; i < landing; i++) {
        expect(back[i].s, lessThanOrEqualTo(start + 1e-6), reason: 'frame $i');
      }
      for (var i = landing; i < back.length; i++) {
        final t = timeOf(15.3 + frame, i);
        expect(back[i].s, closeTo(drawn - 350 + 10 * (t - 15.3), 1e-3));
      }
    });

    test('a slide interrupted by a small correction has no pulse', () {
      final track = runningTrack(1000, 10);
      // Due to land at 15.77 s.
      track.update(onRoute(15, 1950, 10), route: eastRoute);
      final sliding = frames(track, 15, 15.3);
      final drawn = sliding.last.s!;
      // 50 m ahead of where it is drawn: an ease, not a slide.
      track.update(onRoute(15.3, drawn + 50, 10), route: eastRoute);
      final eased = frames(track, 15.3 + frame, 18);
      expectNoFade(eased);
      for (final state in sliding) {
        expect(state.catchingUp, isTrue);
        expect(state.recalibration, isNull);
      }
      for (final state in eased) {
        expect(state.catchingUp, isFalse);
        expect(state.recalibration, isNull);
      }
    });

    test('a small correction leaves a pulse already running to finish', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 1950, 10), route: eastRoute);
      final before = frames(track, 15, 16);
      expect(before.last.recalibration, isNotNull);
      track.update(onRoute(16, before.last.s! + 20, 10), route: eastRoute);
      final after = frames(track, 16 + frame, 17);
      final since = 16 + frame - 15 - slideSeconds(800);
      expect(after.first.recalibration, closeTo(since / pulse, 1e-4));
    });

    test('no pulse for normal updates', () {
      final track = runningTrack(1000, 10);
      final updates = [
        onRoute(15, 1230, 10),
        onRoute(30, 1350, 10),
        onRoute(45, 1450, 0),
        onRoute(105, 1460, 5),
      ];
      for (var i = 0; i < updates.length; i++) {
        track.update(updates[i], route: eastRoute);
        final from = updates[i].recordedAt.difference(origin).inSeconds;
        for (final state in frames(track, from, from + 15)) {
          expect(state.recalibration, isNull);
          expect(state.catchingUp, isFalse);
        }
      }
    });

    test('no pulse for a fade after a gap: the fade is the cue', () {
      final track = runningTrack(1000, 10, seconds: 130);
      track.update(onRoute(120, 2150, 10, lineId: '390'), route: eastRoute);
      final states = frames(track, 130, 132);
      expectFade(states);
      for (final state in states) {
        expect(state.recalibration, isNull);
      }
    });
  });
}
