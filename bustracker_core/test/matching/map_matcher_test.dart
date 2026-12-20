import 'package:bustracker_core/src/matching/map_matcher.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';
import 'package:test/test.dart';

import '../support/plane.dart';

const outbound = RouteDirection.outbound;
const inbound = RouteDirection.inbound;
const fortyFiveSeconds = Duration(seconds: 45);

void main() {
  // Both directions on one 3 km road: outbound runs east along y = 0,
  // inbound west along y = -4 (the other side of the road).
  final sameRoad = MapMatcher({
    outbound: lineThrough([(0, 0), (3000, 0)]),
    inbound: lineThrough([(3000, -4), (0, -4)]),
  });

  group('a first fix where the directions overlap', () {
    test('without a hint takes the smaller offset', () {
      expect(sameRoad.match(xy(1000, -1)).direction, outbound);
      expect(sameRoad.match(xy(1000, -3)).direction, inbound);
    });

    test('with a hint takes the hinted direction', () {
      final result = sameRoad.match(xy(1000, -1), hint: inbound);
      expect(result.direction, inbound);
      expect(result.s, closeTo(2000, 0.5));
      expect(result.state.direction, inbound);
      expect(result.state.s, result.s);
    });
  });

  test('a clearly smaller offset beats the hint where the lines diverge', () {
    // One-way streets 150 m apart.
    final parallel = MapMatcher({
      outbound: lineThrough([(0, 0), (3000, 0)]),
      inbound: lineThrough([(3000, 150), (0, 150)]),
    });
    final result = parallel.match(xy(1000, 5), hint: inbound);
    expect(result.direction, outbound);
    expect(result.offsetMetres, closeTo(5, 0.1));
  });

  group('with a previous match on the shared road', () {
    const previous = MatchState(direction: outbound, s: 1000);

    test('progress keeps the direction over a slightly smaller offset', () {
      final fix = xy(1300, -3.5);
      expect(sameRoad.match(fix).direction, inbound);
      final result = sameRoad.match(
        fix,
        previous: previous,
        sincePrevious: fortyFiveSeconds,
      );
      expect(result.direction, outbound);
      expect(result.s, closeTo(1300, 0.5));
    });

    test('progress outweighs a contradicting hint', () {
      final result = sameRoad.match(
        xy(1300, -2),
        hint: inbound,
        previous: previous,
        sincePrevious: fortyFiveSeconds,
      );
      expect(result.direction, outbound);
    });

    test('a bus that seems to reverse is switched to the other direction', () {
      final result = sameRoad.match(
        xy(500, -2),
        previous: previous,
        sincePrevious: fortyFiveSeconds,
      );
      expect(result.direction, inbound);
      expect(result.s, closeTo(2500, 0.5));
    });
  });

  group('at the end of a direction', () {
    const nearEnd = MatchState(direction: outbound, s: 2950);
    final turnedRound = xy(2700, -3);

    test('a fix on the start of the other direction switches', () {
      final result = sameRoad.match(
        turnedRound,
        previous: nearEnd,
        sincePrevious: const Duration(seconds: 60),
      );
      expect(result.direction, inbound);
      expect(result.s, closeTo(300, 0.5));
    });

    test('the switch survives a hint still naming the old direction', () {
      final result = sameRoad.match(
        turnedRound,
        hint: outbound,
        previous: nearEnd,
        sincePrevious: const Duration(seconds: 60),
      );
      expect(result.direction, inbound);
    });

    test('a bus still on its way to the end does not switch', () {
      final result = sameRoad.match(
        xy(2980, -2.5),
        previous: const MatchState(direction: outbound, s: 2900),
        sincePrevious: const Duration(seconds: 10),
      );
      expect(result.direction, outbound);
      expect(result.s, closeTo(2980, 0.5));
    });
  });

  group('off route', () {
    test('a diverted bus keeps its direction along the other line', () {
      // One-way pair 70 m apart; the bus is diverted along inbound's street.
      final pair = MapMatcher({
        outbound: lineThrough([(0, 0), (3000, 0)]),
        inbound: lineThrough([(3000, 70), (0, 70)]),
      });
      final first = pair.match(
        xy(1300, 68),
        previous: const MatchState(direction: outbound, s: 1000),
        sincePrevious: fortyFiveSeconds,
      );
      expect(first.direction, outbound);
      expect(first.onRoute, isFalse);
      expect(first.s, closeTo(1300, 0.5));

      for (final hint in [null, outbound]) {
        final second = pair.match(
          xy(1600, 68),
          hint: hint,
          previous: first.state,
          sincePrevious: fortyFiveSeconds,
        );
        expect(second.direction, outbound, reason: 'hint $hint');
        expect(second.s, closeTo(1600, 0.5), reason: 'hint $hint');
      }
    });

    test('a single far-off fix on the shared road does not flip direction', () {
      final glitch = sameRoad.match(
        xy(1300, -120),
        previous: const MatchState(direction: outbound, s: 1000),
        sincePrevious: fortyFiveSeconds,
      );
      expect(glitch.direction, outbound);
      expect(glitch.onRoute, isFalse);

      final next = sameRoad.match(
        xy(1350, -1),
        previous: glitch.state,
        sincePrevious: const Duration(seconds: 15),
      );
      expect(next.direction, outbound);
      expect(next.s, closeTo(1350, 0.5));
    });

    test('a fix beyond offRouteMetres is flagged, one within is not', () {
      expect(sameRoad.match(xy(1500, 100)).onRoute, isFalse);
      expect(sameRoad.match(xy(1500, 100)).offsetMetres, closeTo(100, 0.1));
      expect(sameRoad.match(xy(1500, 40)).onRoute, isTrue);
    });

    test('the threshold is configurable', () {
      final strict = MapMatcher(sameRoad.lines, offRouteMetres: 30);
      expect(strict.match(xy(1500, 40)).onRoute, isFalse);
    });

    test('a fix off both lines, as at a terminus stand, follows the hint', () {
      // Outbound ends at (3000, 0); inbound starts at (3000, 150).
      final stand = MapMatcher({
        outbound: lineThrough([(0, 0), (3000, 0)]),
        inbound: lineThrough([(3000, 150), (0, 150)]),
      });
      final fix = xy(3100, 120);
      expect(stand.match(fix).direction, inbound);
      final hinted = stand.match(fix, hint: outbound);
      expect(hinted.direction, outbound);
      expect(hinted.s, closeTo(hinted.state.s, 0));
      expect(hinted.onRoute, isFalse);
    });
  });

  group('a looping line', () {
    // Crosses its first leg at (500, 0): there at s = 500 and s = 2500.
    final loop = MapMatcher({
      outbound: lineThrough([
        (0, 0),
        (1000, 0),
        (1000, 500),
        (500, 500),
        (500, -500),
      ]),
    });
    final crossing = xy(503, 2);

    test('without a previous match takes the closer pass', () {
      expect(loop.match(crossing).s, closeTo(503, 1));
    });

    test('a previous match keeps the bus on the pass it can reach', () {
      final late = loop.match(
        crossing,
        previous: const MatchState(direction: outbound, s: 2350),
        sincePrevious: const Duration(seconds: 10),
      );
      expect(late.s, closeTo(2498, 1));
      expect(late.onRoute, isTrue);

      final early = loop.match(
        crossing,
        previous: const MatchState(direction: outbound, s: 350),
        sincePrevious: const Duration(seconds: 10),
      );
      expect(early.s, closeTo(503, 1));
    });
  });
}
