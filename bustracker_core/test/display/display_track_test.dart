import 'package:bustracker_core/src/display/display_state.dart';
import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import 'display_test_support.dart';

void main() {
  group('prediction', () {
    test('extrapolates s + v·t along the line, heading along the tangent', () {
      final track = DisplayTrack()
        ..update(onRoute(0, 1000, 10), route: eastRoute);
      final state = track.stateAt(at(30));
      expect(state.s, closeTo(1300, 1e-3));
      expect(distanceMetres(state.position, xy(1300, 0)), lessThan(0.5));
      expect(state.headingDegrees, closeTo(90, 0.01));
      expect(state.isAnimating, isTrue);
      expect(state.pastHorizon, isFalse);
    });

    test('holds after the horizon, and says so', () {
      final track = DisplayTrack()
        ..update(onRoute(0, 1000, 10), route: eastRoute);
      expect(track.stateAt(at(119)).pastHorizon, isFalse);
      final held = track.stateAt(at(200));
      expect(held.s, closeTo(1000 + 10 * 120, 1e-3));
      expect(held.pastHorizon, isTrue);
      expect(held.isAnimating, isFalse);
      expect(track.stateAt(at(400)).s, held.s);
    });

    test('clamps to the ends of the line', () {
      final end = DisplayTrack()
        ..update(onRoute(0, eastLine.length - 50, 10), route: eastRoute);
      end.stateAt(at(0));
      final atEnd = end.stateAt(at(30));
      expect(atEnd.s, eastLine.length);
      expect(atEnd.isAnimating, isFalse);

      final start = DisplayTrack()
        ..update(onRoute(0, -20, 0), route: eastRoute);
      expect(start.stateAt(at(1)).s, 0);
    });

    test('a new bus fades in where it is', () {
      final track = DisplayTrack()
        ..update(onRoute(0, 1000, 0), route: eastRoute);
      expect(track.stateAt(at(5)).opacity, 0);
      expect(track.stateAt(at(5.15)).opacity, closeTo(0.5, 1e-3));
      expect(track.stateAt(at(5.15)).isAnimating, isTrue);
      final settled = track.stateAt(at(5.3));
      expect(settled.opacity, 1);
      expect(settled.s, 1000);
      expect(settled.isAnimating, isFalse);
    });

    test('an update recorded before the latest is ignored', () {
      final track = DisplayTrack()
        ..update(onRoute(10, 1000, 10), route: eastRoute);
      expect(track.update(onRoute(5, 0, 10), route: eastRoute), isFalse);
      expect(track.stateAt(at(10)).s, 1000);
    });
  });

  group('corrections', () {
    test('a target ahead is eased onto within 2.5 s', () {
      final track = runningTrack(1000, 10);
      // 80 m ahead of the drawn 1150 m.
      track.update(onRoute(15, 1230, 10), route: eastRoute);
      final states = frames(track, 15, 20);
      expectNoFade(states);
      expect(states.first.s, closeTo(1150, 1e-3));
      for (final step in steps(states)) {
        expect(step, greaterThanOrEqualTo(0));
        expect(step, lessThan(1.5));
      }
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final target = 1230 + 10 * (t - 15);
        if (t >= 17.5) expect(states[i].s, closeTo(target, 1e-3));
        if (t > 15.1 && t < 17.4) expect(states[i].s, lessThan(target));
      }
    });

    test('the drawn speed carries on smoothly into a slower correction', () {
      final track = runningTrack(1000, 10, seconds: 14.9);
      final before = frames(track, 14.9, 15);
      // Slightly ahead, but much slower: the bus must not stop dead.
      track.update(onRoute(15, 1160, 2), route: eastRoute);
      final after = frames(track, 15, 20);
      final speedBefore = steps(before).last / frame;
      final speeds = [for (final step in steps(after)) step / frame];
      expect(speeds.first, closeTo(speedBefore, 0.5));
      for (var i = 1; i < speeds.length; i++) {
        expect(speeds[i], greaterThanOrEqualTo(0));
        expect((speeds[i] - speeds[i - 1]).abs(), lessThan(0.5));
      }
      expect(speeds.last, closeTo(2, 1e-3));
      expect(after.last.s, closeTo(1160 + 2 * 5, 1e-3));
    });

    test('a target just behind that passes within the blend eases', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 1140, 10), route: eastRoute);
      final states = frames(track, 15, 18);
      expectNoFade(states);
      for (final step in steps(states)) {
        expect(step, greaterThan(0));
      }
      expect(states.last.s, closeTo(1140 + 30, 1e-3));
    });

    test('a target behind holds the bus, then follows once it passes', () {
      final track = runningTrack(1000, 10);
      // 50 m behind the drawn 1150 m; the target reaches it at 20 s.
      track.update(onRoute(15, 1100, 10), route: eastRoute);
      final states = frames(track, 15, 25);
      expectNoFade(states);
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final s = states[i].s!;
        final target = 1100 + 10 * (t - 15);
        expect(s, greaterThanOrEqualTo(target - 1e-3));
        if (t <= 19.45) expect(s, 1150, reason: 'held at $t s');
        if (t >= 20.55) expect(s, closeTo(target, 1e-3));
      }
      for (final step in steps(states)) {
        expect(step, inInclusiveRange(0, 10 * frame + 1e-3));
      }
    });

    test('a stopped bus a few metres behind holds for good', () {
      final track = runningTrack(1000, 10);
      track
        ..update(onRoute(15, 1140, 0), route: eastRoute)
        ..stateAt(at(15));
      final state = track.stateAt(at(60));
      expect(state.s, 1150);
      expect(state.opacity, 1);
      expect(state.isAnimating, isFalse);
    });

    // Each correction is taken at drawnFrom, and the bus ends at endS two
    // seconds later.
    for (final (name, drawnFrom, update, endS) in [
      ('stopped 50 m behind, never passing', 15, onRoute(15, 1100, 0), 1100.0),
      (
        '50 m behind at 2 m/s, passing in 25 s',
        15,
        onRoute(15, 1100, 2),
        1100.0 + 2 * 2,
      ),
      (
        'fast enough, but stopped 30 m short at 121 s by the horizon',
        118,
        onRoute(1, 950, 10),
        950.0 + 10 * 119,
      ),
    ]) {
      test('a hold that would outlast 8 s fades instead: $name', () {
        final track = runningTrack(1000, 10, seconds: drawnFrom);
        track.update(update, route: eastRoute);
        final states = frames(track, drawnFrom, drawnFrom + 2);
        expectFade(states);
        expect(states.last.s, closeTo(endS, 1e-3));
      });
    }

    test('after a while undrawn, an update snaps to its target', () {
      final track = runningTrack(1000, 10);
      // Not drawn from 15 s to 30 s; the old trajectory would be at 1300 m.
      track.update(onRoute(25, 1200, 10), route: eastRoute);
      final state = track.stateAt(at(30));
      expect(state.s, closeTo(1250, 1e-3));
      expect(state.opacity, 1);
    });

    test('after a while undrawn, a discontinuity still fades', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(25, 1200, 10, lineId: '390'), route: eastRoute);
      expect(track.stateAt(at(30)).opacity, 1);
      expect(track.stateAt(at(30.3)).opacity, lessThan(0.05));
      expect(track.stateAt(at(31)).s, closeTo(1260, 1e-3));
    });

    test('after a while undrawn, a large correction still catches up', () {
      final track = runningTrack(1000, 10);
      // From where the bus would be, 1300 m: 850 m back takes 0.8 s.
      track.update(onRoute(25, 400, 10), route: eastRoute);
      final start = track.stateAt(at(30));
      expect(start.opacity, 1);
      expect(start.catchingUp, isTrue);
      expect(start.s, closeTo(1300, 1e-3));
      expect(track.stateAt(at(30.3)).opacity, 1);
      expect(track.stateAt(at(31)).s, closeTo(460, 1e-3));
    });

    test('after a 100 ms hitch, an update still eases', () {
      final track = runningTrack(1000, 10);
      track.update(onRoute(15, 1230, 10), route: eastRoute);
      final state = track.stateAt(at(15.1));
      expect(state.s, lessThan(1155));
    });
  });

  group('discontinuities fade rather than glide', () {
    /// Expects every state in [states], drawn from 15 s, to lie on the old
    /// trajectory [before] until the fade's midpoint and on [after] from it.
    void expectSwitchAtMidFade(
      List<DisplayState> states,
      double Function(double t) before,
      double Function(double t) after,
    ) {
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final expected = t < 15.3 - 1e-9 ? before(t) : after(t);
        expect(states[i].s, closeTo(expected, 1e-3), reason: 'at $t s');
      }
    }

    // The bus is drawn at 2150 m east. Each change lands it beside where it
    // is drawn, or 800 m ahead: past largeForwardMetres, where the same line
    // and direction would slide instead.
    for (final (change, lineId, direction, route, heading) in [
      ('line', '390', RouteDirection.outbound, eastRoute, 90.0),
      ('direction', '73', RouteDirection.inbound, westRoute, 270.0),
    ]) {
      for (final (where, east) in [
        ('close by', 2150.0),
        ('far ahead', 2950.0),
      ]) {
        test('a change of $change, $where', () {
          // The westbound line runs back from the east end, 20 m north.
          final s = identical(route, westRoute) ? westLine.length - east : east;
          final track = runningTrack(2000, 10);
          track.update(
            onRoute(15, s, 10, lineId: lineId, direction: direction),
            route: route,
          );
          final states = frames(track, 15, 17);
          expectFade(states);
          expect(states.any((state) => state.catchingUp), isFalse);
          expectSwitchAtMidFade(
            states,
            (t) => 2000 + 10 * t,
            (t) => s + 10 * (t - 15),
          );
          expect(states.last.headingDegrees, closeTo(heading, 0.01));
        });
      }
    }

    test('the first update after a reset', () {
      final track = runningTrack(2000, 10)..reset();
      track.update(onRoute(15, 2150, 10), route: eastRoute);
      expectFade(frames(track, 15, 17));
    });

    test('a discontinuity during a fade-in fades out from where it is', () {
      final track = DisplayTrack()
        ..update(onRoute(0, 1000, 0), route: eastRoute);
      track.stateAt(at(0));
      expect(track.stateAt(at(0.15)).opacity, closeTo(0.5, 1e-3));
      track.update(onRoute(1, 3000, 0), route: eastRoute);
      final states = frames(track, 0.15, 1);
      for (var i = 1; i < states.length; i++) {
        final change = (states[i].opacity - states[i - 1].opacity).abs();
        expect(change, lessThanOrEqualTo(frame / 0.3 + 1e-3));
      }
      expect(states.last.s, 3000);
    });
  });

  group('off route', () {
    test('glides in a straight line to the fix, then holds', () {
      final track = DisplayTrack()..update(offRoute(0, xy(0, 0), heading: 45));
      frames(track, 0, 15);
      final fix = xy(100, 100);
      track.update(offRoute(15, fix, heading: 45));
      final states = frames(track, 15, 20);
      expectNoFade(states);
      var lastDistance = double.infinity;
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        final distance = distanceMetres(states[i].position, fix);
        expect(distance, lessThanOrEqualTo(lastDistance + 1e-9));
        lastDistance = distance;
        expect(states[i].s, isNull);
        expect(states[i].headingDegrees, 45);
        if ((t - 16.25).abs() < frame / 2) {
          expect(distanceMetres(states[i].position, xy(50, 50)), lessThan(1));
        }
        if (t >= 17.5) expect(states[i].position, fix);
      }
      expect(states.last.isAnimating, isFalse);
    });

    test('without a reported bearing, heads the way it glides', () {
      final track = DisplayTrack()..update(offRoute(0, xy(0, 0)));
      frames(track, 0, 15);
      track.update(offRoute(15, xy(100, 0)));
      expect(track.stateAt(at(16)).headingDegrees, closeTo(90, 0.01));
    });

    test('leaving the route nearby glides off it', () {
      final track = runningTrack(1000, 10);
      final fix = xy(1180, 40);
      track.update(offRoute(15, fix, heading: 30));
      final states = frames(track, 15, 20);
      expectSmoothGlide(states, from: xy(1150, 0));
      expect(states.last.position, fix);
      expect(states.last.headingDegrees, 30);
      expect(states.last.s, isNull);
    });

    test('leaving the route far away fades', () {
      final track = runningTrack(1000, 10);
      track.update(offRoute(15, xy(1150, 2000)));
      final states = frames(track, 15, 17);
      expectFade(states);
      expect(states.last.position, xy(1150, 2000));
    });

    test('rejoining the route nearby glides onto it', () {
      final track = DisplayTrack()..update(offRoute(0, xy(1000, 30)));
      frames(track, 0, 15);
      track.update(onRoute(15, 1020, 10), route: eastRoute);
      final states = frames(track, 15, 20);
      expectSmoothGlide(states, from: xy(1000, 30));
      for (var i = 0; i < states.length; i++) {
        final t = timeOf(15, i);
        if (t < 17.5 - 1e-9) {
          expect(states[i].s, isNull);
        } else {
          expect(states[i].s, closeTo(1020 + 10 * (t - 15), 1e-3));
        }
      }
    });

    test('rejoining the route far away fades', () {
      final track = DisplayTrack()..update(offRoute(0, xy(1000, 1500)));
      frames(track, 0, 15);
      track.update(onRoute(15, 1000, 10), route: eastRoute);
      final states = frames(track, 15, 17);
      expectFade(states);
      expect(states.last.s, closeTo(1000 + 10 * 2, 1e-3));
    });

    test('an on-route update without its route is drawn at the fix', () {
      final fix = xy(1000, 0);
      final track = DisplayTrack()
        ..update(
          TrackUpdate(
            lineId: '73',
            recordedAt: at(0),
            lat: fix.lat,
            lon: fix.lon,
            s: 1000,
            v: 10,
          ),
        );
      final state = track.stateAt(at(5));
      expect(state.position, fix);
      expect(state.s, isNull);
    });
  });
}

/// Expects [states] to start at [from] and move continuously, fully
/// opaque, with no frame jumping more than a metre.
void expectSmoothGlide(List<DisplayState> states, {required GeoPoint from}) {
  expect(distanceMetres(states.first.position, from), lessThan(0.5));
  for (var i = 1; i < states.length; i++) {
    expect(states[i].opacity, 1);
    final step = distanceMetres(states[i].position, states[i - 1].position);
    expect(step, lessThan(1));
  }
}
