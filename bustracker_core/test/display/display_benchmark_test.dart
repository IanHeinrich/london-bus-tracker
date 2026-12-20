import 'dart:math' as math;

import 'package:bustracker_core/src/display/display_track.dart';
import 'package:bustracker_core/src/drawing/simplify_route.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../fixtures/route73.dart';
import 'display_test_support.dart';

void main() {
  test('500 tracks for 600 frames is well within budget', () {
    final lines = {
      for (final d in RouteDirection.values) d: simplifyRoute(route73Points(d)),
    };
    final random = math.Random(500);
    final tracks = <DisplayTrack>[];
    final directions = <RouteDirection>[];
    for (var i = 0; i < 500; i++) {
      final direction = RouteDirection.values[i % 2];
      final line = lines[direction]!.line;
      directions.add(direction);
      tracks.add(
        DisplayTrack()..update(
          onRoute(
            0,
            random.nextDouble() * line.length,
            random.nextDouble() * 12,
            direction: direction,
          ),
          route: lines[direction],
        ),
      );
    }

    final stopwatch = Stopwatch()..start();
    var checksum = 0.0;
    for (var f = 0; f < 600; f++) {
      final now = at(f * frame);
      if (f == 300) {
        // A server update for every bus, either side of where it is drawn.
        for (var i = 0; i < tracks.length; i++) {
          final s = tracks[i].stateAt(now).s!;
          tracks[i].update(
            onRoute(
              5,
              s + random.nextDouble() * 200 - 100,
              random.nextDouble() * 12,
              direction: directions[i],
            ),
            route: lines[directions[i]],
          );
        }
      }
      for (final track in tracks) {
        final state = track.stateAt(now);
        checksum += state.position.lat + state.headingDegrees;
      }
    }
    stopwatch.stop();

    expect(checksum.isFinite, isTrue);
    // 300,000 calls, measured at about 10 ms on a desktop. 2 s leaves a
    // slow machine 200 times that, and still catches a slowdown of that
    // order, such as a per-call allocation storm.
    expect(
      stopwatch.elapsed,
      lessThan(const Duration(seconds: 2)),
      reason: 'took ${stopwatch.elapsedMilliseconds} ms',
    );
  });
}
