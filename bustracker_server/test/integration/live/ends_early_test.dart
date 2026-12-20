import 'dart:async';

import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/fake_clock.dart';
import '../support/fake_network_source.dart';
import '../support/live_app.dart';
import '../support/network_seed.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// A route 73 bus running inbound (towards Oxford Circus) past the Angel
/// and along Pentonville Road through the recorded polls. Its real
/// `DestinationRef` is the inbound terminus.
const _bus = 'LTZ1742';

/// The first poll in which [_bus] has a newer fix than in poll 0.
const _nextFixPoll = 7;

/// Inbound stops of route 73 (34 in all), by their index in calling order.
const _islingtonGreen = '490008515D'; // 16, behind the bus
const _kingsCross = '490000129R'; // 22
const _stephenStreet = '490002124ZZ'; // 30
const _tottenhamCourtRoad = '490000235YB'; // 31, two before the end
const _wardourStreet = '490014214HE'; // 32, one before the end
const _oxfordCircus = '490010689KB'; // 33, the terminus

/// Tottenham Court Road on the outbound side: not an inbound stop.
const _outboundTottenhamCourtRoad = '490000235V';

/// The column of a recorded row holding `DestinationRef`.
const _destinationColumn = 7;

/// [poll] with [_bus]'s `DestinationRef` replaced by [destination].
RecordedPoll _withDestination(RecordedPoll poll, String? destination) =>
    RecordedPoll(poll.fetched, poll.responseTimestamp, [
      for (final row in poll.rows)
        row[0] == _bus ? [...row.take(_destinationColumn), destination] : row,
    ]);

/// Route 73 inbound as recorded, plus a scheduled short route ending at
/// King's Cross.
RouteSequence _inboundWithShortRoute() {
  final recorded = route73(TravelDirection.inbound);
  final ids = recorded.orderedRoutes.single.naptanIds;
  return RouteSequence(
    lineId: '73',
    direction: TravelDirection.inbound,
    stopSequences: recorded.stopSequences,
    lineStrings: recorded.lineStrings,
    orderedRoutes: [
      ...recorded.orderedRoutes,
      OrderedRoute(
        name: 'Stoke Newington Common to King\'s Cross',
        naptanIds: ids.take(ids.indexOf(_kingsCross) + 1).toList(),
        serviceType: 'Regular',
      ),
    ],
  );
}

void main() {
  final logs = recordLogs();

  withServerpod('Given live buses whose BODS DestinationRef ends their trip', (
    sessionBuilder,
    endpoints,
  ) {
    final polls = route73Polls();
    late FakeClock clock;
    late ReplayVehicleSource bods;
    late LivePoller poller;
    late FakeNetworkSource tfl;

    setUp(() async {
      clock = FakeClock(polls.first.fetched);
      bods = ReplayVehicleSource();
      NetworkIndex.shared = NetworkIndex();
      // Streams here always subscribe at once.
      resetSharedState(clock: clock, delay: neverTimesOut);
      poller = replayPoller(bods);
      tfl = FakeNetworkSource();
      await seedNetwork(sessionBuilder.build(), tfl);
      logs.records.clear();
    });

    /// Polls [poll] at its fetch time, keeping demand up by asking for a
    /// line.
    Future<void> play(RecordedPoll poll) async {
      clock.now = poll.fetched;
      await endpoints.live.lineVehicles(sessionBuilder, '73');
      bods.current = poll;
      expect(
        await poller.pollOnce(sessionBuilder.build()),
        PollOutcome.polled,
      );
    }

    /// Plays the first polls with [_bus] heading for [destination], then
    /// opens a stream and returns its snapshot.
    Future<(LiveApp, LiveUpdate)> streamWith(String? destination) async {
      for (final poll in polls.take(3)) {
        await play(_withDestination(poll, destination));
      }
      final app = LiveApp(
        (subscriptions) =>
            endpoints.live.subscribe(sessionBuilder, subscriptions),
      );
      addTearDown(app.close);
      app.subscribe(route73Box, zoom: 13);
      final snapshot = await app.next();
      expect(snapshot.isSnapshot, isTrue);
      return (app, snapshot);
    }

    LiveVehicle busIn(LiveUpdate update) =>
        update.vehicles.singleWhere((v) => v.plate == _bus);

    void expectEndsEarlyAt(LiveVehicle v, String stopName) {
      expect(v.flags, contains(LiveVehicleFlag.endsEarly));
      expect(v.endsAt, stopName);
    }

    void expectRunsToTheEnd(LiveVehicle v) {
      expect(v.flags, isNot(contains(LiveVehicleFlag.endsEarly)));
      expect(v.endsAt, isNull);
    }

    test(
      'when a trip ends at a stop ahead, well before the end of the route, '
      'then the stream marks the bus with the stop\'s name, and unmarks it '
      'once its trip runs to the end again',
      () async {
        final (app, snapshot) = await streamWith(_stephenStreet);

        expectEndsEarlyAt(busIn(snapshot), 'Stephen Street');
        final others = snapshot.vehicles.where((v) => v.plate != _bus);
        expect(others, isNotEmpty);
        for (final v in others) {
          expectRunsToTheEnd(v);
        }

        await play(_withDestination(polls[_nextFixPoll], _oxfordCircus));
        final delta = await app.next();

        expect(delta.isSnapshot, isFalse);
        expectRunsToTheEnd(busIn(delta));
      },
    );

    final destinations = <(String, String?, String?)>[
      (
        'a trip ends two stops before the end',
        _tottenhamCourtRoad,
        'Tottenham Court Road Station',
      ),
      ('a trip ends one stop before the end', _wardourStreet, null),
      ('a trip ends at the route\'s terminus', _oxfordCircus, null),
      ('the trip\'s last stop is behind the bus', _islingtonGreen, null),
      (
        'the trip\'s last stop is not on the bus\'s direction',
        _outboundTottenhamCourtRoad,
        null,
      ),
      ('there is no DestinationRef', null, null),
      (
        'a trip ends where no scheduled route does',
        _kingsCross,
        'King\'s Cross Station',
      ),
    ];
    for (final (situation, destination, endsAt) in destinations) {
      test(
        'when $situation then the bus is ${endsAt == null ? 'not ' : ''}marked',
        () async {
          final (_, snapshot) = await streamWith(destination);

          if (endsAt == null) {
            expectRunsToTheEnd(busIn(snapshot));
          } else {
            expectEndsEarlyAt(busIn(snapshot), endsAt);
          }
        },
      );
    }

    test(
      'when a trip ends where a scheduled short route ends then the bus is not '
      'marked',
      () async {
        tfl.setSequence(_inboundWithShortRoute());
        await seedNetwork(sessionBuilder.build(), tfl);

        final (_, snapshot) = await streamWith(_kingsCross);

        expectRunsToTheEnd(busIn(snapshot));
      },
    );

    test(
      'when no refresh has stored the termini yet then a trip ending where a '
      'scheduled short route ends is not marked',
      () async {
        tfl.setSequence(_inboundWithShortRoute());
        await seedNetwork(sessionBuilder.build(), tfl);
        final session = sessionBuilder.build();
        final inbound = await storedShape(
          session,
          '73',
          RouteDirection.inbound,
        );
        await RouteShape.db.updateRow(
          session,
          inbound.copyWith(terminusNaptanIds: null),
        );

        final (_, snapshot) = await streamWith(_kingsCross);

        expectRunsToTheEnd(busIn(snapshot));
      },
    );

    group('when asking for a line\'s buses', () {
      Future<LiveSnapshot> lineVehicles(String lineId) =>
          endpoints.live.lineVehicles(sessionBuilder, lineId);

      test(
        'then every bus on the line comes back wherever it is, in order '
        'along each direction, with its ends-early label',
        () async {
          final (_, all) = await streamWith(_stephenStreet);

          final line = await lineVehicles('73');

          expect(line.serverTime, clock.now);
          expect(line.truncated, isFalse);
          expect(
            {for (final v in line.vehicles) v.plate},
            {
              for (final v in all.vehicles)
                if (v.lineId == '73') v.plate,
            },
          );
          expect(line.vehicles, isNotEmpty);
          expectEndsEarlyAt(
            line.vehicles.singleWhere((v) => v.plate == _bus),
            'Stephen Street',
          );
          final directions = [for (final v in line.vehicles) v.direction];
          final firstInbound = directions.indexOf(RouteDirection.inbound);
          expect(
            directions.skip(firstInbound + 1),
            everyElement(isNot(RouteDirection.outbound)),
          );
          for (final direction in RouteDirection.values) {
            final s = [
              for (final v in line.vehicles)
                if (v.direction == direction && v.s != null) v.s!,
            ];
            expect(s, orderedEquals([...s]..sort()));
          }
          expect(await lineVehicles('N73'), _hasNoVehicles);
          expect(await lineVehicles('999'), _hasNoVehicles);
        },
      );

      test('then someone counts as watching, so the feed is polled', () async {
        expect(LivePipeline.shared.demand.isActive, isFalse);

        await lineVehicles('73');

        expect(LivePipeline.shared.demand.isActive, isTrue);
        bods.current = polls.first;
        expect(
          await poller.pollOnce(sessionBuilder.build()),
          PollOutcome.polled,
        );
      });
    });
  });
}

final Matcher _hasNoVehicles = isA<LiveSnapshot>().having(
  (s) => s.vehicles,
  'vehicles',
  isEmpty,
);
