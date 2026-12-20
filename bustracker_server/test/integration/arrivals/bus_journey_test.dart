import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/arrivals_replay.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given a bus\'s journey over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final arrivals = ArrivalsReplay(sessionBuilder, endpoints);

    setUp(arrivals.start);

    test(
      'when a bus is predicted on two trips then its journey lists the '
      'current trip\'s stops in order with names, and its live position',
      () async {
        await arrivals.replay();
        final route = await arrivals.route73(RouteDirection.outbound);
        final bus = await arrivals.bus(behindPlate);
        final next = firstStopAhead(route, bus.s!);
        final ids = [
          for (final stop in route.stops.skip(next)) stop.naptanId,
        ];
        arrivals.tfl.vehicles[behindPlate] = [
          for (var i = ids.length - 1; i >= 0; i--)
            arrivals.predict(behindPlate, ids[i], Duration(minutes: 1 + i)),
          arrivals.predict(
            behindPlate,
            'ARRTESTNEXTTRIP',
            const Duration(minutes: 29),
            tripId: '391700',
            direction: TravelDirection.inbound,
          ),
        ];

        final journey = await arrivals.forBus(behindPlate);

        expect(journey.serverTime, arrivals.clock.now);
        expect(journey.predictionsAt, arrivals.clock.now);
        expect(journey.vehicle!.plate, behindPlate);
        expect(journey.vehicle!.recordedAt, bus.recordedAt);
        expect([for (final c in journey.calls) c.naptanId], ids);
        expect(
          [for (final c in journey.calls) c.stopName],
          [
            for (final stop in route.stops.skip(next)) stop.name,
          ],
        );
        for (final call in journey.calls) {
          expect(call.earliest.isBefore(arrivals.clock.now), isFalse);
          expect(call.latest.isAfter(call.expectedArrival), isTrue);
        }
        expect(journey.endsAt, isNull);
        expect(arrivals.tfl.requested, ['vehicle:$behindPlate']);
      },
    );

    test(
      'when a trip\'s predictions stop well short of the end of its route '
      'then the journey says where it ends, and a bus TfL does not know '
      'has no calls',
      () async {
        await arrivals.replay();
        final route = await arrivals.route73(RouteDirection.outbound);
        final bus = await arrivals.bus(behindPlate);
        final next = firstStopAhead(route, bus.s!);
        final last = next + 3;
        expect(last, lessThan(route.stops.length - 2));
        arrivals.tfl.vehicles[behindPlate] = [
          for (var i = next; i <= last; i++)
            arrivals.predict(
              behindPlate,
              route.stops[i].naptanId,
              Duration(minutes: 1 + i - next),
            ),
        ];

        final journey = await arrivals.forBus(behindPlate);
        final unknown = await arrivals.forBus(noGpsPlate);

        expect(journey.calls, hasLength(4));
        expect(journey.endsAt, route.stops[last].name);
        expect(unknown.vehicle, isNull);
        expect(unknown.calls, isEmpty);
        expect(unknown.endsAt, isNull);
      },
    );

    test(
      'when a bus with no live position is predicted at a stop then asking '
      'about it reaches TfL, while a plate seen nowhere does not',
      () async {
        final stops = await arrivals.knownStops(3);
        arrivals.tfl.stops[stops[0]] = [
          arrivals.predict(noGpsPlate, stops[0], const Duration(minutes: 2)),
        ];
        arrivals.tfl.vehicles[noGpsPlate] = [
          arrivals.predict(noGpsPlate, stops[1], const Duration(minutes: 4)),
          arrivals.predict(noGpsPlate, stops[2], const Duration(minutes: 6)),
        ];
        arrivals.tfl.vehicles['XX98ARR'] = [
          arrivals.predict('XX98ARR', stops[1], const Duration(minutes: 4)),
        ];
        await arrivals.atStop(stops[0]);

        final seen = await arrivals.forBus(noGpsPlate);
        final unseen = await arrivals.forBus('XX98ARR');

        expect(seen.vehicle, isNull);
        expect([for (final c in seen.calls) c.naptanId], [stops[1], stops[2]]);
        expect(unseen.calls, isEmpty);
        expect(arrivals.tfl.requested, [
          'stop:${stops[0]}',
          'vehicle:$noGpsPlate',
        ]);
      },
    );
  });
}
