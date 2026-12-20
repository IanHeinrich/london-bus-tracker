import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_state.dart';
import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import 'display_test_support.dart';

void main() {
  group('random sessions', () {
    test('close updates: never backwards, no teleports, holds exercised', () {
      final random = math.Random(73);
      var behind = 0;
      for (var run = 0; run < 24; run++) {
        behind += runSession(random, wild: false, label: 'close $run');
      }
      expect(behind, greaterThan(40), reason: 'corrections behind');
    });

    test('wild updates: never backwards or teleporting outside a fade', () {
      final random = math.Random(390);
      var behind = 0;
      for (var run = 0; run < 24; run++) {
        behind += runSession(random, wild: true, label: 'wild $run');
      }
      expect(behind, greaterThan(10), reason: 'corrections behind');
    });

    test('updates with stops: never backwards', () {
      final stops = [for (var s = 150.0; s < eastLine.length; s += 300) s];
      final random = math.Random(1300);
      for (var run = 0; run < 12; run++) {
        runSession(random, wild: false, label: 'close $run', stops: stops);
        runSession(random, wild: true, label: 'wild $run', stops: stops);
      }
    });
  });
}

/// The fastest a target moves in [runSession], in m/s.
const double sessionTopSpeed = 15;

/// The fastest the drawn bus may move outside a fade or a catch-up, in m/s:
/// a Hermite ease covers at most 3 times its rise per blend, and the rise
/// is at most [DisplayTuning.largeForwardMetres] ahead plus a blend of the
/// fastest target.
final double speedBound = () {
  final blend = secondsOf(tuning.blendDuration);
  return 3 * (tuning.largeForwardMetres + sessionTopSpeed * blend) / blend +
      sessionTopSpeed;
}();

/// Drives a new track through five minutes of random updates and frames,
/// checking every pair of consecutive frames. Returns how many corrections
/// up to 300 m behind the drawn bus were taken without a fade.
///
/// Updates come every 5-30 s, sometimes within 2 s of the last (mid ease),
/// sometimes after 150 s of silence (past the horizon); some repeat the last
/// update, some are recorded before it. Frames are mostly 60 fps, with
/// 100 ms hitches and the odd 30 s gap. With [wild], updates also jump far
/// either way, leave the route, change direction or line, reset, and run
/// to the end of the line.
///
/// Fully opaque frames, neither catching up, must never move faster than
/// [speedBound], and such frames on the line no more than
/// [DisplayTuning.maxUnseenGap] apart must never move backwards.
///
/// With [stops], every update on [eastRoute] is given them.
int runSession(
  math.Random random, {
  required bool wild,
  required String label,
  List<double>? stops,
}) {
  final track = DisplayTrack();
  var t = 0.0;
  var trueS = random.nextDouble() * 3000;
  var trueV = random.nextDouble() * 12;
  TrackUpdate? sent;
  SimplifiedRoute? sentRoute;
  var nextUpdateAt = 0.0;
  DisplayState? previous;
  var previousT = 0.0;
  var behindHandled = 0;
  double? pendingBehindCheck;
  final unseenGap = secondsOf(tuning.maxUnseenGap);

  double r() => random.nextDouble();

  while (t < 300) {
    if (t >= nextUpdateAt) {
      final roll = r();
      final lastRecorded = sent == null
          ? 0.0
          : sent.recordedAt.difference(origin).inMicroseconds / 1e6;
      final recorded = math.max(lastRecorded, t - r() * 20);
      final trueAtRecorded = trueS - trueV * (t - recorded);
      if (sent != null && roll < 0.08) {
        track.update(
          sent,
          route: sentRoute,
          stops: identical(sentRoute, eastRoute) ? stops : null,
        );
      } else if (sent != null && roll < 0.12) {
        expect(
          track.update(
            onRoute(lastRecorded - 5, trueS, trueV),
            route: eastRoute,
            stops: stops,
          ),
          isFalse,
        );
      } else if (wild && roll < 0.17) {
        sent = offRoute(recorded, xy(trueAtRecorded, r() * 300));
        sentRoute = null;
        track.update(sent);
      } else if (wild && roll < 0.22) {
        sent = onRoute(
          recorded,
          r() * 5000,
          r() * sessionTopSpeed,
          direction: RouteDirection.inbound,
        );
        sentRoute = westRoute;
        track.update(sent, route: westRoute);
      } else if (wild && roll < 0.26) {
        sent = onRoute(recorded, trueAtRecorded, trueV, lineId: '390');
        sentRoute = eastRoute;
        track.update(sent, route: eastRoute, stops: stops);
      } else if (wild && roll < 0.29) {
        sent = onRoute(recorded, trueAtRecorded, trueV);
        sentRoute = eastRoute;
        track
          ..reset()
          ..update(sent, route: eastRoute, stops: stops);
      } else if (wild && roll < 0.34) {
        sent = onRoute(recorded, trueAtRecorded + (r() - 0.5) * 2000, trueV);
        sentRoute = eastRoute;
        track.update(sent, route: eastRoute, stops: stops);
      } else if (wild && roll < 0.38) {
        sent = onRoute(recorded, eastLine.length - r() * 100, 12);
        sentRoute = eastRoute;
        track.update(sent, route: eastRoute, stops: stops);
      } else {
        final s = trueAtRecorded + (r() - 0.5) * (wild ? 200 : 60);
        final v = math.max(0.0, trueV + (r() - 0.5) * (wild ? 6 : 2));
        sent = onRoute(recorded, s, v);
        sentRoute = eastRoute;
        track.update(sent, route: eastRoute, stops: stops);
        final drawn = previous?.s;
        final target =
            s + v * math.min(t - recorded, secondsOf(tuning.maxExtrapolation));
        if (drawn != null && target < drawn && target >= drawn - 300) {
          pendingBehindCheck = t;
        }
      }
      final gap = r();
      nextUpdateAt =
          t + (gap < 0.15 ? r() * 2 : (gap < 0.17 ? 150 : 5 + r() * 25));
    }

    final state = track.stateAt(at(t));
    final last = previous;
    if (last != null) {
      final dt = t - previousT;
      final reason = '$label at $t s, after ${dt.toStringAsFixed(3)} s';
      if (last.opacity == 1 &&
          state.opacity == 1 &&
          !last.catchingUp &&
          !state.catchingUp) {
        final moved = distanceMetres(last.position, state.position);
        expect(
          moved,
          lessThanOrEqualTo(speedBound * dt + 0.01),
          reason: reason,
        );
        if (last.s != null && state.s != null && dt <= unseenGap) {
          expect(state.s, greaterThanOrEqualTo(last.s!), reason: reason);
        }
      }
      if (pendingBehindCheck != null && t > pendingBehindCheck) {
        if (state.opacity == 1 && dt <= unseenGap) behindHandled++;
        pendingBehindCheck = null;
      }
    }
    previous = state;
    previousT = t;

    final hitch = r();
    final dt = hitch < 0.0005 ? 30.0 : (hitch < 0.05 ? 0.1 : frame);
    t += dt;
    trueS = (trueS + trueV * dt).clamp(0.0, eastLine.length);
    trueV = (trueV + (r() - 0.5) * 0.2 * math.sqrt(dt / frame)).clamp(
      0.0,
      12.0,
    );
  }
  return behindHandled;
}
