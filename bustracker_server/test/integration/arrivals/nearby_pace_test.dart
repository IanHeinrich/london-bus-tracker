import 'package:bustracker_server/src/features/arrivals/arrivals_cache.dart';
import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/nearby_pace.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/fake_clock.dart';
import '../support/fake_prediction_source.dart';
import '../support/network_seed.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given Nearby refreshes paced by TfL demand', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;
    late FakePredictionSource tfl;
    late List<String> stops;

    /// Puts arrivals and the pace on a budget of [capacity] requests at
    /// once, refilled at [perMinute], with 30 % kept back from batches.
    void budget({required int capacity, required double perMinute}) {
      final budget = TflBudget(
        clock: clock.call,
        capacity: capacity,
        perMinute: perMinute,
        batchReserve: 0.3,
      );
      ArrivalsCache.shared = ArrivalsCache(
        sourceFor: (_) => tfl,
        clock: clock.call,
        budget: budget,
      );
      NearbyPace.shared = NearbyPace(clock: clock.call, budget: budget);
    }

    setUp(() async {
      clock = FakeClock(DateTime.utc(2026, 12, 12, 17));
      resetSharedState(clock: clock);
      tfl = FakePredictionSource();
      await seedNetwork(sessionBuilder.build());
      final route = await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.outbound,
      );
      stops = [for (final s in route!.stops.take(13)) s.naptanId];
    });

    Future<NearbyArrivals> nearby(List<String> ids) =>
        endpoints.arrivals.nearbyArrivals(sessionBuilder, ids);

    /// The twelve Nearby stops a test cycles through.
    List<String> nearbyStops() => stops.take(12).toList();

    /// Asks for [ids] every 10 s for [duration], and returns each interval
    /// the server moved to, with when, starting with the first answer's.
    /// Stops early once [until] holds for the latest interval. The clock
    /// ends at the last ask.
    Future<List<(DateTime, int)>> askEvery10s(
      List<String> ids,
      Duration duration, {
      bool Function(int interval)? until,
    }) async {
      final changes = <(DateTime, int)>[];
      final end = clock.now.add(duration);
      while (true) {
        final seconds = (await nearby(ids)).refreshSeconds;
        if (changes.isEmpty || changes.last.$2 != seconds) {
          changes.add((clock.now, seconds));
        }
        if (until?.call(seconds) ?? false) break;
        if (!clock.now.isBefore(end)) break;
        clock.advance(const Duration(seconds: 10));
      }
      return changes;
    }

    /// Expects each change in [changes] to be one step at most, and to come
    /// only once the demand window reflects the change before it.
    void expectSettledSteps(List<(DateTime, int)> changes) {
      for (var i = 1; i < changes.length; i++) {
        final (at, seconds) = changes[i];
        final (beforeAt, before) = changes[i - 1];
        final ratio = seconds / before;
        expect(
          ratio,
          inInclusiveRange(
            1 / Limits.nearbyPaceStep - 0.02,
            Limits.nearbyPaceStep + 0.02,
          ),
          reason: 'change $i: $before s to $seconds s',
        );
        if (i > 1) {
          final settle =
              Limits.nearbyPaceSettle + Duration(seconds: before) * 1.1;
          expect(
            at.difference(beforeAt),
            greaterThanOrEqualTo(settle - const Duration(seconds: 1)),
            reason: 'change $i came too soon',
          );
        }
      }
    }

    test('when Nearby demand is well within the budget then the app is told '
        'to refresh every 30 s', () async {
      budget(capacity: 25, perMinute: 250);

      final changes = await askEvery10s(
        stops.take(2).toList(),
        const Duration(minutes: 3),
      );

      expect([for (final c in changes) c.$2], [30]);
    });

    test('when Nearby demand stays over the batch share then the interval '
        'grows a step at a time, each once the last has shown in the demand, '
        'up to 120 s', () async {
      // A share of 4.2 a minute: twelve stops every 10 s are far beyond it.
      budget(capacity: 10, perMinute: 6);

      final changes = await askEvery10s(
        nearbyStops(),
        const Duration(minutes: 30),
        until: (seconds) => seconds == 120,
      );

      final seconds = [for (final c in changes) c.$2];
      expect(seconds.first, 30);
      expect(seconds.last, 120);
      expect(seconds, orderedEquals([...seconds]..sort()));
      expectSettledSteps(changes);
    });

    test('when Nearby demand falls away then the interval shrinks back to '
        '30 s a step at a time', () async {
      budget(capacity: 10, perMinute: 6);
      await askEvery10s(
        nearbyStops(),
        const Duration(minutes: 30),
        until: (seconds) => seconds == 120,
      );

      final changes = await askEvery10s(
        const [],
        const Duration(minutes: 30),
        until: (seconds) => seconds == 30,
      );

      final seconds = [for (final c in changes) c.$2];
      expect(seconds.first, 120);
      expect(seconds.last, 30);
      expect(seconds, orderedEquals([...seconds]..sort((a, b) => b - a)));
      expectSettledSteps(changes);
    });

    test('when the interval is long then an answer under half of it old is '
        'served to Nearby without asking TfL, while a single stop asks '
        'again', () async {
      budget(capacity: 10, perMinute: 6);
      await askEvery10s(
        nearbyStops(),
        const Duration(minutes: 30),
        until: (seconds) => seconds == 120,
      );
      final other = stops[12];
      final single = await endpoints.arrivals.atStop(sessionBuilder, other);
      final fetchedAt = single.predictionsAt;
      clock.advance(const Duration(seconds: 45));
      final asked = tfl.fetches;

      final answer = await nearby([other]);

      expect(answer.refreshSeconds, 120);
      expect(answer.stops.single?.predictionsAt, fetchedAt);
      expect(tfl.fetches, asked);

      final again = await endpoints.arrivals.atStop(sessionBuilder, other);

      expect(again.predictionsAt, clock.now);
      expect(tfl.fetches, asked + 1);
    });

    test('when clients refresh at the pace they are given then the interval '
        'settles where their demand fits the share, and stays there', () async {
      budget(capacity: 25, perMinute: 250);
      // Ten clients, each with twelve stops of its own, so each refresh
      // misses all twelve: demand is 10 x 12 per interval, and fits the
      // share of 175 a minute between about 41 s and 55 s.
      final seeded = await seedStops(
        sessionBuilder.build(),
        idPrefix: 'PACE',
        stops: [
          for (var i = 0; i < 120; i++)
            (name: 'Pace stop $i', lat: 51.5, lon: -0.1),
        ],
      );
      NetworkIndex.shared = NetworkIndex();
      final ids = [for (final s in seeded) s.naptanId];
      final start = clock.now;
      // Staggered, as the app's jitter spreads them.
      final nextAt = [
        for (var c = 0; c < 10; c++) start.add(Duration(seconds: 3 * c)),
      ];
      final seen = <(Duration, int)>[];
      while (clock.now.difference(start) < const Duration(minutes: 40)) {
        for (var c = 0; c < 10; c++) {
          if (clock.now.isBefore(nextAt[c])) continue;
          final answer = await nearby(ids.sublist(c * 12, c * 12 + 12));
          seen.add((clock.now.difference(start), answer.refreshSeconds));
          nextAt[c] = clock.now.add(Duration(seconds: answer.refreshSeconds));
        }
        clock.advance(const Duration(seconds: 1));
      }

      final settled = [
        for (final (at, seconds) in seen)
          if (at >= const Duration(minutes: 10)) seconds,
      ];
      expect(settled, everyElement(inInclusiveRange(38, 60)));
      expect(settled.toSet().length, lessThanOrEqualTo(3));
      expect(
        [for (final (_, s) in seen) s],
        isNot(contains(Limits.nearbyMaxInterval.inSeconds)),
      );
    });

    test('when one client cycles through stops nobody else asks about then '
        'it cannot slow Nearby for everyone on its own', () async {
      // A share of 56 a minute: twelve new stops every 10 s, uncapped,
      // would be 72.
      budget(capacity: 25, perMinute: 80);
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => const ClientAddress(clientIp: '203.0.113.5'),
      );
      final seeded = await seedStops(
        sessionBuilder.build(),
        idPrefix: 'CYCLE',
        stops: [
          for (var i = 0; i < 240; i++)
            (name: 'Cycled stop $i', lat: 51.5, lon: -0.1),
        ],
      );
      NetworkIndex.shared = NetworkIndex();
      final ids = [for (final s in seeded) s.naptanId];
      final intervals = <int>{};
      var unanswered = 0;

      for (var call = 0; call < 60; call++) {
        if (call > 0) clock.advance(const Duration(seconds: 10));
        final from = (call * 12) % ids.length;
        final answer = await nearby(ids.sublist(from, from + 12));
        intervals.add(answer.refreshSeconds);
        unanswered += answer.stops.where((s) => s == null).length;
      }

      expect(intervals, {30});
      expect(unanswered, greaterThan(0));
    });
  });
}
