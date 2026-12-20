import 'dart:async';

import 'package:bustracker_server/src/features/arrivals/arrival_join.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:test/test.dart';

import '../support/arrivals_replay.dart';
import '../support/fake_prediction_source.dart';
import '../support/network_seed.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

/// An inbound route 73 bus.
const _inboundPlate = 'LTZ1209';

void main() {
  final logs = recordLogs();

  withServerpod('Given the arrivals endpoint over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final arrivals = ArrivalsReplay(sessionBuilder, endpoints);

    setUp(() async {
      await arrivals.start();
      logs.records.clear();
    });

    test(
      'when buses are predicted at a stop then each row carries its live '
      'bus, rows are soonest first, and a plate with no fix has none',
      () async {
        await arrivals.replay();
        final route = await arrivals.route73(RouteDirection.outbound);
        final behind = await arrivals.bus(behindPlate);
        final ahead = await arrivals.bus(aheadPlate);
        final target = firstStopAhead(route, ahead.s!);
        final stop = route.stops[target].naptanId;
        arrivals.tfl.stops[stop] = [
          arrivals.predict(behindPlate, stop, const Duration(minutes: 8)),
          arrivals.predict(
            noGpsPlate,
            stop,
            const Duration(minutes: 5),
            tripId: '1',
          ),
          arrivals.predict(aheadPlate, stop, const Duration(minutes: 3)),
        ];

        final answer = await arrivals.atStop(stop);

        expect(answer.naptanId, stop);
        expect(answer.serverTime, arrivals.clock.now);
        expect(answer.predictionsAt, arrivals.clock.now);
        expect(
          [for (final a in answer.arrivals) a.plate],
          [
            aheadPlate,
            noGpsPlate,
            behindPlate,
          ],
        );
        final rows = {for (final a in answer.arrivals) a.plate: a};
        expect(rows[aheadPlate]!.vehicle!.recordedAt, ahead.recordedAt);
        expect(rows[aheadPlate]!.vehicle!.s, ahead.s);
        expect(rows[behindPlate]!.vehicle!.recordedAt, behind.recordedAt);
        expect(rows[noGpsPlate]!.vehicle, isNull);
        expect(rows[noGpsPlate]!.stopsAway, isNull);
        expect(rows[noGpsPlate]!.metresAway, isNull);
        for (final row in answer.arrivals) {
          expect(row.lineId, '73');
          expect(row.lineName, '73');
          expect(row.direction, RouteDirection.outbound);
          expect(row.destination, 'Stoke Newington, Common');
        }
        expect(rows[noGpsPlate]!.tripId, '1');
      },
    );

    test(
      'when a stop is stored with a lower-case letter then it gets arrivals '
      'asked in either case, and TfL is asked with the id as stored',
      () async {
        useFreshNetworkIndex();
        final stop = (await seedStop(
          sessionBuilder.build(),
          idSuffix: 'lower',
          name: 'Lower Case Stop',
        )).naptanId;
        arrivals.tfl.stops[stop] = [
          arrivals.predict(noGpsPlate, stop, const Duration(minutes: 5)),
        ];

        final upper = await arrivals.atStop(stop.toUpperCase());
        final lower = await arrivals.atStop(stop.toLowerCase());
        final batch = await arrivals.nearby([
          stop.toLowerCase(),
          stop.toUpperCase(),
        ]);

        for (final answer in [upper, lower, ...batch]) {
          expect(answer!.naptanId, stop);
          expect([for (final a in answer.arrivals) a.plate], [noGpsPlate]);
        }
        expect(arrivals.tfl.requested, ['stop:$stop']);
      },
    );

    test(
      'when a bus is on the stop\'s route then stops and metres away are '
      'counted along it from the bus, and are null for a stop behind it or '
      'off its matched direction',
      () async {
        await arrivals.replay();
        final outbound = await arrivals.route73(RouteDirection.outbound);
        final inbound = await arrivals.route73(RouteDirection.inbound);
        final bus = await arrivals.bus(behindPlate);
        final next = firstStopAhead(
          outbound,
          bus.s!,
          margin: ArrivalJoin.atStopTolerance,
        );
        final third = next + 2;
        final behindIndex = outbound.stopS.lastIndexWhere(
          (s) => s != null && s < bus.s! - 200,
        );
        final stops = [
          outbound.stops[next].naptanId,
          outbound.stops[third].naptanId,
          outbound.stops[behindIndex].naptanId,
          inbound.stops[inbound.stops.length ~/ 2].naptanId,
        ];
        for (final stop in stops) {
          arrivals.tfl.stops[stop] = [
            arrivals.predict(behindPlate, stop, const Duration(minutes: 4)),
          ];
        }

        final answers = [for (final stop in stops) await arrivals.atStop(stop)];
        final rows = [for (final a in answers) a.arrivals.single];

        expect(rows[0].stopsAway, 1);
        expect(
          rows[0].metresAway,
          closeTo(outbound.stopS[next]! - bus.s!, 1e-6),
        );
        expect(rows[1].stopsAway, 3);
        expect(
          rows[1].metresAway,
          closeTo(outbound.stopS[third]! - bus.s!, 1e-6),
        );
        expect(rows[2].stopsAway, isNull);
        expect(rows[2].metresAway, isNull);
        expect(rows[3].stopsAway, isNull);
        expect(rows[3].metresAway, isNull);
        for (final row in rows) {
          expect(row.vehicle, isNotNull);
        }
      },
    );

    test(
      'when a bus\'s last fix is over 90 s old then its row still carries '
      'it, flagged stale, with its recorded time to count the age from',
      () async {
        await arrivals.replay();
        final route = await arrivals.route73(RouteDirection.outbound);
        final bus = await arrivals.bus(behindPlate);
        final stop = route.stops[firstStopAhead(route, bus.s!)].naptanId;
        arrivals.tfl.stops[stop] = [
          arrivals.predict(behindPlate, stop, const Duration(minutes: 6)),
        ];

        final fresh = (await arrivals.atStop(stop)).arrivals.single.vehicle!;
        arrivals.clock.now = bus.recordedAt.add(const Duration(seconds: 91));
        final later = await arrivals.atStop(stop);
        final stale = later.arrivals.single.vehicle!;

        expect(fresh.flags, isNot(contains(LiveVehicleFlag.stale)));
        expect(stale.flags, contains(LiveVehicleFlag.stale));
        expect(stale.recordedAt, bus.recordedAt);
        expect(
          later.serverTime.difference(stale.recordedAt),
          greaterThan(const Duration(seconds: 90)),
        );
      },
    );

    test(
      'when predictions are near, far, old or past then each gets a range '
      'skewed late, never starting before now, and a passed one is dropped',
      () async {
        final now = arrivals.clock.now;
        arrivals.tfl.stops[knownStop] = [
          // 15% of 10 min is 90 s: 30 s before, 60 s after.
          arrivals.predict('ARRTEST1', knownStop, const Duration(minutes: 10)),
          // Made a minute ago 11 min away: 99 s, plus half the age, 129 s.
          arrivals.predict(
            'ARRTEST2',
            knownStop,
            const Duration(minutes: 10),
            age: const Duration(minutes: 1),
          ),
          // 15% of 40 min is 6 min, capped at 4: 80 s before, 160 s after.
          arrivals.predict('ARRTEST3', knownStop, const Duration(minutes: 40)),
          // 30 s at least: 10 s before would be in the past.
          arrivals.predict('ARRTEST4', knownStop, const Duration(seconds: 5)),
          // Due 15 s ago with a 30 s range: still within it.
          arrivals.predict('ARRTEST5', knownStop, const Duration(seconds: -15)),
          // Due 2 min ago: the whole range has passed.
          arrivals.predict('ARRTEST6', knownStop, const Duration(minutes: -2)),
        ];

        final rows = {
          for (final a in (await arrivals.atStop(knownStop)).arrivals)
            a.plate: a,
        };

        void expectRange(String plate, int beforeS, int afterS) {
          final row = rows[plate]!;
          expect(
            row.expectedArrival.difference(row.earliest),
            Duration(seconds: beforeS),
            reason: plate,
          );
          expect(
            row.latest.difference(row.expectedArrival),
            Duration(seconds: afterS),
            reason: plate,
          );
        }

        expect(rows.keys, isNot(contains('ARRTEST6')));
        expectRange('ARRTEST1', 30, 60);
        expectRange('ARRTEST2', 43, 86);
        expectRange('ARRTEST3', 80, 160);
        expect(rows['ARRTEST4']!.earliest, now);
        expect(
          rows['ARRTEST4']!.latest,
          now.add(const Duration(seconds: 25)),
        );
        expect(rows['ARRTEST5']!.earliest, now);
        expect(rows['ARRTEST5']!.expectedArrival.isBefore(now), isTrue);
        expect(rows['ARRTEST5']!.latest.isAfter(now), isTrue);
        for (final row in rows.values) {
          expect(row.earliest.isBefore(now), isFalse, reason: row.plate);
          expect(row.vehicle, isNull);
        }
      },
    );

    test(
      'when rows tie or a bus is predicted twice then rows are ordered by '
      'expected time then plate, one per bus and trip, the next call kept',
      () async {
        const stop = knownStop;
        arrivals.tfl.stops[stop] = [
          arrivals.predict('ARRTESTC', stop, const Duration(minutes: 7)),
          arrivals.predict('ARRTESTB', stop, const Duration(minutes: 4)),
          arrivals.predict('ARRTESTA', stop, const Duration(minutes: 4)),
          // A loop: the same bus and trip twice, then its next trip.
          arrivals.predict('ARRTESTD', stop, const Duration(minutes: 12)),
          arrivals.predict('ARRTESTD', stop, const Duration(minutes: 2)),
          arrivals.predict(
            'ARRTESTD',
            stop,
            const Duration(minutes: 30),
            tripId: '9',
          ),
        ];

        final rows = (await arrivals.atStop(stop)).arrivals;

        expect(
          [for (final r in rows) '${r.plate}/${r.tripId}'],
          [
            'ARRTESTD/391656',
            'ARRTESTA/391656',
            'ARRTESTB/391656',
            'ARRTESTC/391656',
            'ARRTESTD/9',
          ],
        );
        for (var i = 1; i < rows.length; i++) {
          expect(
            rows[i].expectedArrival.isBefore(rows[i - 1].expectedArrival),
            isFalse,
          );
        }
      },
    );

    test(
      'when the same stop is asked for again within 30 s then TfL is asked '
      'once, concurrent callers share one request, and after 30 s it is '
      'asked again',
      () async {
        arrivals.tfl.stops[knownStop] = [
          arrivals.predict('ARRTEST1', knownStop, const Duration(minutes: 10)),
        ];
        final fetchedAt = arrivals.clock.now;
        final gate = arrivals.tfl.gate = Completer<void>();

        final concurrent = [
          arrivals.atStop(knownStop),
          arrivals.atStop(knownStop),
        ];
        await pumpEventQueue();
        gate.complete();
        arrivals.tfl.gate = null;
        final answers = await Future.wait(concurrent);
        expect(arrivals.tfl.fetches, 1);

        arrivals.clock.advance(const Duration(seconds: 29));
        final cached = await arrivals.atStop(knownStop);
        expect(arrivals.tfl.fetches, 1);

        arrivals.clock.advance(const Duration(seconds: 2));
        final refreshed = await arrivals.atStop(knownStop);
        expect(arrivals.tfl.fetches, 2);

        for (final a in [...answers, cached]) {
          expect(a.predictionsAt, fetchedAt);
          expect(a.arrivals.single.plate, 'ARRTEST1');
        }
        expect(refreshed.predictionsAt, arrivals.clock.now);
        expect(arrivals.tfl.requested.toSet(), {'stop:$knownStop'});
      },
    );

    test(
      'when TfL fails then the last answer is served while under two '
      'minutes old, no retry is made for 10 s, and after that the caller '
      'is told arrivals are unavailable',
      () async {
        final fetchedAt = arrivals.clock.now;
        arrivals.tfl.stops[knownStop] = [
          arrivals.predict('ARRTEST1', knownStop, const Duration(minutes: 20)),
        ];
        await arrivals.atStop(knownStop);

        arrivals.tfl.failure = tflFailure();
        arrivals.clock.advance(const Duration(seconds: 60));
        final onFailure = await arrivals.atStop(knownStop);
        expect(arrivals.tfl.fetches, 2);
        arrivals.clock.advance(const Duration(seconds: 9));
        final remembered = await arrivals.atStop(knownStop);
        expect(arrivals.tfl.fetches, 2);
        arrivals.clock.advance(const Duration(seconds: 2));
        final retried = await arrivals.atStop(knownStop);
        expect(arrivals.tfl.fetches, 3);

        for (final a in [onFailure, remembered, retried]) {
          expect(a.predictionsAt, fetchedAt);
          expect(a.serverTime.isAfter(fetchedAt), isTrue);
          expect(a.arrivals.single.plate, 'ARRTEST1');
        }
        expect(
          logs.records.where(
            (r) =>
                r.severity == LogLevel.warning &&
                r.message.contains('Arrival predictions fetch failed'),
          ),
          hasLength(2),
        );

        arrivals.clock.now = fetchedAt.add(const Duration(minutes: 2));
        await expectLater(
          arrivals.atStop(knownStop),
          throwsA(isA<ArrivalsUnavailableException>()),
        );
      },
    );

    test(
      'when TfL fails and nothing is held then both calls are told arrivals '
      'are unavailable',
      () async {
        await arrivals.replay();
        arrivals.tfl.failure = tflFailure();

        await expectLater(
          arrivals.atStop(knownStop),
          throwsA(isA<ArrivalsUnavailableException>()),
        );
        await expectLater(
          arrivals.forBus(behindPlate),
          throwsA(isA<ArrivalsUnavailableException>()),
        );
        expect(arrivals.tfl.requested, [
          'stop:$knownStop',
          'vehicle:$behindPlate',
        ]);
      },
    );

    test(
      'when arrivals are asked for again within a second then the buses are '
      'not all rebuilt, the answer still carries the time now, and after a '
      'second they are',
      () async {
        await arrivals.replay();
        final live = LivePipeline.shared;
        await arrivals.atStop(knownStop);
        final built = live.frame();

        arrivals.clock.advance(const Duration(seconds: 1));
        final stop = await arrivals.atStop(knownStop);
        final bus = await arrivals.forBus(behindPlate);

        expect(live.frame(), same(built));
        expect(stop.serverTime, arrivals.clock.now);
        expect(bus.serverTime, arrivals.clock.now);

        arrivals.clock.advance(const Duration(milliseconds: 1));
        await arrivals.atStop(knownStop);

        expect(live.frame().builtAt, arrivals.clock.now);
      },
    );

    test(
      'when nobody watches the map then an arrivals call alone keeps the '
      'live feed polled',
      () async {
        arrivals.bods.current = arrivals.polls.first;
        expect(await arrivals.pollOnce(), PollOutcome.noDemand);

        await arrivals.atStop(knownStop);

        expect(await arrivals.pollOnce(), PollOutcome.polled);
      },
    );

    test(
      'when the inbound bus is predicted at its own stop then it is joined '
      'on its matched direction',
      () async {
        await arrivals.replay();
        final route = await arrivals.route73(RouteDirection.inbound);
        final bus = await arrivals.bus(_inboundPlate);
        final next = firstStopAhead(
          route,
          bus.s!,
          margin: ArrivalJoin.atStopTolerance,
        );
        final stop = route.stops[next].naptanId;
        arrivals.tfl.stops[stop] = [
          arrivals.predict(
            _inboundPlate,
            stop,
            const Duration(minutes: 2),
            direction: TravelDirection.inbound,
          ),
        ];

        final row = (await arrivals.atStop(stop)).arrivals.single;

        expect(row.direction, RouteDirection.inbound);
        expect(row.vehicle!.direction, RouteDirection.inbound);
        expect(row.stopsAway, 1);
      },
    );

    test(
      'when a stop is not in the network, or a plate is malformed or not '
      'live, then the answer is empty and TfL is not asked',
      () async {
        await arrivals.replay();
        final stop = await arrivals.atStop(unknownStop);
        final journeys = [
          for (final plate in [
            'LTZ/1521',
            'LTZ.1521',
            '../LTZ1521',
            '',
            'L',
            noGpsPlate,
          ])
            await arrivals.forBus(plate),
        ];

        expect(stop.naptanId, unknownStop);
        expect(stop.arrivals, isEmpty);
        expect(stop.serverTime, arrivals.clock.now);
        for (final journey in journeys) {
          expect(journey.vehicle, isNull);
          expect(journey.calls, isEmpty);
          expect(journey.endsAt, isNull);
        }
        expect(arrivals.tfl.fetches, 0);

        await arrivals.atStop(' ${knownStop.toLowerCase()} ');
        await arrivals.forBus('ltz 1536');
        expect(arrivals.tfl.requested, [
          'stop:$knownStop',
          'vehicle:$behindPlate',
        ]);
      },
    );

    test(
      'when a bus is just short of a stop then that stop counts as reached '
      'and the stop after it is the next one',
      () async {
        final routes = {
          for (final direction in RouteDirection.values)
            direction: await arrivals.route73(direction),
        };
        LiveVehicle? bus;
        late int at;
        for (final poll in arrivals.polls) {
          arrivals.clock.now = poll.fetched;
          await arrivals.lineBuses();
          arrivals.bods.current = poll;
          await arrivals.pollOnce();
          for (final v in await arrivals.lineBuses()) {
            final s = v.s;
            final direction = v.direction;
            if (s == null || direction == null) continue;
            final stopS = routes[direction]!.stopS;
            final i = stopS.indexWhere(
              (x) => x != null && x > s && x <= s + ArrivalJoin.atStopTolerance,
            );
            if (i >= 0 && i + 1 < stopS.length) {
              bus = v;
              at = i;
            }
          }
          if (bus != null) break;
        }
        expect(bus, isNotNull, reason: 'no bus just short of a stop');
        final route = routes[bus!.direction]!;
        final stops = [route.stops[at].naptanId, route.stops[at + 1].naptanId];
        final direction = bus.direction == RouteDirection.outbound
            ? TravelDirection.outbound
            : TravelDirection.inbound;
        for (final stop in stops) {
          arrivals.tfl.stops[stop] = [
            arrivals.predict(
              bus.plate,
              stop,
              const Duration(minutes: 1),
              direction: direction,
            ),
          ];
        }

        final reached = (await arrivals.atStop(stops[0])).arrivals.single;
        final next = (await arrivals.atStop(stops[1])).arrivals.single;

        expect(reached.vehicle!.s, bus.s);
        expect(reached.stopsAway, 0);
        expect(reached.metresAway, 0);
        expect(next.stopsAway, 1);
        expect(next.metresAway, closeTo(route.stopS[at + 1]! - bus.s!, 1e-6));
      },
    );
  });
}
