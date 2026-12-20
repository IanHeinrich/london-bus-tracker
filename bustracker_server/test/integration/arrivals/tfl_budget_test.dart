import 'package:bustracker_server/src/features/arrivals/arrivals_cache.dart';
import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/failure_of.dart';
import '../support/fake_clock.dart';
import '../support/fake_prediction_source.dart';
import '../support/network_seed.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// A plate shaped like a real one, for predictions at a stop.
const _plate = 'LTZ1521';

void main() {
  recordLogs();

  withServerpod('Given arrivals behind a TfL budget', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;
    late FakePredictionSource tfl;
    late List<String> stops;

    /// Plates the live feed reports, so asking about them reaches TfL.
    late List<String> buses;

    /// Puts arrivals on a budget of [capacity] requests at once, refilled
    /// at [perMinute], with 30 % kept back from batches.
    void budget({required int capacity, required double perMinute}) {
      ArrivalsCache.shared = ArrivalsCache(
        sourceFor: (_) => tfl,
        clock: clock.call,
        budget: TflBudget(
          clock: clock.call,
          capacity: capacity,
          perMinute: perMinute,
          batchReserve: 0.3,
        ),
      );
    }

    setUp(() async {
      final poll = route73Polls().first;
      clock = FakeClock(poll.fetched);
      resetSharedState(clock: clock);
      tfl = FakePredictionSource();
      await seedNetwork(sessionBuilder.build());
      final route = await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.outbound,
      );
      stops = [for (final s in route!.stops.take(12)) s.naptanId];
      LivePipeline.shared.demand.touch();
      await pollReplay(sessionBuilder.build(), poll);
      buses = [
        for (final v in LivePipeline.shared.store.liveVehicles(clock.now))
          v.plate,
      ];
    });

    test('when the budget runs low then stop batches stop first, a stop or '
        'a bus the rider opened uses what is left, and then nothing is '
        'fetched', () async {
      // Ten at once, three kept back from batches; one more a minute.
      budget(capacity: 10, perMinute: 1);

      final batch = (await endpoints.arrivals.nearbyArrivals(
        sessionBuilder,
        stops.take(10).toList(),
      )).stops;

      expect(
        [for (final s in batch) s != null],
        [
          for (var i = 0; i < 10; i++) i < 7,
        ],
      );
      expect(tfl.fetches, 7);

      await endpoints.arrivals.atStop(sessionBuilder, stops[10]);
      await endpoints.arrivals.atStop(sessionBuilder, stops[11]);
      await endpoints.arrivals.forBus(sessionBuilder, buses[0]);
      expect(tfl.fetches, 10);

      expect(
        await failureOf<ArrivalsUnavailableException>(
          endpoints.arrivals.atStop(sessionBuilder, stops[7]),
        ),
        isNotNull,
      );
      expect(
        await failureOf<ArrivalsUnavailableException>(
          endpoints.arrivals.forBus(sessionBuilder, buses[1]),
        ),
        isNotNull,
      );
      expect(tfl.fetches, 10);
    });

    test('when the budget is spent then a stop fetched under two minutes ago '
        'gets that answer, one never fetched is unavailable, and one '
        'fetched longer ago is unavailable too', () async {
      // One at once, refilled one every four minutes.
      budget(capacity: 1, perMinute: 0.25);
      final fetchedAt = clock.now;
      tfl.stops[stops[0]] = [
        prediction(
          _plate,
          stops[0],
          now: fetchedAt,
          inTime: const Duration(minutes: 5),
        ),
      ];
      await endpoints.arrivals.atStop(sessionBuilder, stops[0]);

      // Past the cache's 30 s, so these would fetch if the budget allowed.
      clock.advance(const Duration(seconds: 45));
      final stale = await endpoints.arrivals.atStop(sessionBuilder, stops[0]);
      final batch = (await endpoints.arrivals.nearbyArrivals(sessionBuilder, [
        stops[0],
        stops[1],
      ])).stops;

      expect(stale.predictionsAt, fetchedAt);
      expect([for (final a in stale.arrivals) a.plate], [_plate]);
      expect(batch.first?.predictionsAt, fetchedAt);
      expect(batch.last, isNull);
      expect(
        await failureOf<ArrivalsUnavailableException>(
          endpoints.arrivals.atStop(sessionBuilder, stops[1]),
        ),
        isNotNull,
      );
      expect(tfl.fetches, 1);

      clock.advance(const Duration(seconds: 76));
      expect(
        await failureOf<ArrivalsUnavailableException>(
          endpoints.arrivals.atStop(sessionBuilder, stops[0]),
        ),
        isNotNull,
      );
      expect(tfl.fetches, 1);
    });

    test('when the budget refills then a stop is fetched again', () async {
      budget(capacity: 1, perMinute: 1);
      await endpoints.arrivals.atStop(sessionBuilder, stops[0]);
      clock.advance(const Duration(seconds: 31));
      await endpoints.arrivals.atStop(sessionBuilder, stops[0]);
      expect(tfl.fetches, 1);

      clock.advance(const Duration(seconds: 30));
      await endpoints.arrivals.atStop(sessionBuilder, stops[0]);

      expect(tfl.fetches, 2);
    });

    test('when one client asks about many stops and buses then it is '
        'refused before it can spend the budget, a held answer still '
        'reaches it, and other clients are not held up', () async {
      budget(capacity: 100, perMinute: 250);
      var from = const ClientAddress(clientIp: '203.0.113.5');
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => from,
      );
      for (var i = 0; i < Limits.tflFetches.burst - 1; i++) {
        await endpoints.arrivals.atStop(sessionBuilder, stops[i]);
      }
      await endpoints.arrivals.forBus(sessionBuilder, buses[0]);

      final refusal = await failureOf<RateLimitedException>(
        endpoints.arrivals.atStop(sessionBuilder, stops[10]),
      );
      final held = await endpoints.arrivals.atStop(sessionBuilder, stops[0]);

      // 30 a minute refills one every 2 s.
      expect(refusal?.retryAfterSeconds, 2);
      expect(held.naptanId, stops[0]);
      expect(tfl.fetches, Limits.tflFetches.burst);

      from = const ClientAddress(clientIp: '203.0.113.6');
      await endpoints.arrivals.atStop(sessionBuilder, stops[10]);
      expect(tfl.fetches, Limits.tflFetches.burst + 1);
    });

    test('when stops and Nearby rows are asked for from many /64s of one '
        'IPv6 /56 then together they reach TfL for twice one client\'s '
        'allowance of each, and the next /56 is not held up', () async {
      budget(capacity: 1000, perMinute: 250);
      var from = const ClientAddress(clientIp: '2001:db8:1:200::1');
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => from,
      );
      var subnet = 0x200;
      void nextSubnet() => from = ClientAddress(
        clientIp: '2001:db8:1:${(subnet++).toRadixString(16)}::1',
      );
      final inbound = await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.inbound,
      );
      final outbound = await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.outbound,
      );
      final every = {
        for (final s in [...outbound!.stops, ...inbound!.stops]) s.naptanId,
      }.toList();
      const single = 2 * 10;
      const batched = 2 * 24;
      expect(Limits.tflFetches.burst * 2, single);
      expect(Limits.tflBatchFetches.burst * 2, batched);
      expect(every.length, greaterThan(batched));

      for (final stop in every.take(single)) {
        nextSubnet();
        await endpoints.arrivals.atStop(sessionBuilder, stop);
      }
      nextSubnet();
      expect(
        await failureOf<RateLimitedException>(
          endpoints.arrivals.atStop(sessionBuilder, every[single]),
        ),
        isNotNull,
      );
      expect(tfl.fetches, single);

      clock.advance(const Duration(minutes: 5));
      for (var i = 0; i < batched; i += 12) {
        nextSubnet();
        await endpoints.arrivals.nearbyArrivals(
          sessionBuilder,
          every.skip(i).take(12).toList(),
        );
      }
      nextSubnet();
      final over = await endpoints.arrivals.nearbyArrivals(sessionBuilder, [
        every[batched],
      ]);
      expect(over.stops, [isNull]);
      expect(tfl.fetches, single + batched);

      from = const ClientAddress(clientIp: '2001:db8:1:300::1');
      await endpoints.arrivals.atStop(sessionBuilder, every[batched]);
      expect(tfl.fetches, single + batched + 1);
    });
  });
}
