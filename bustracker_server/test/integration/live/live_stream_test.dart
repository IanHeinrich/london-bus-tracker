import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/live_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given the live stream over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final live = LiveReplay(sessionBuilder, endpoints);

    setUp(live.start);

    test(
      'when a subscription is sent then the first message is a snapshot of '
      'the buses in its box',
      () async {
        await live.replay(10);
        final app = live.open()..subscribe(angelBox);

        final first = await app.next();

        expect(first.isSnapshot, isTrue);
        expect(first.removed, isEmpty);
        expect(first.serverTime, live.clock.now);
        expect(first.vehicles, isNotEmpty);
        expect(first.vehicles.map((v) => v.lineId).toSet(), contains('73'));
        expectInside(first.vehicles, angelBox);
        expect(
          plates(first.vehicles),
          plates(await live.buses(box: angelBox)),
        );
      },
    );

    test(
      'when another poll is ingested then a delta carries only the buses '
      'whose fix, flags, direction or line changed',
      () async {
        await live.replay(10);
        final app = live.open()..subscribe(route73Box);
        final before = {
          for (final v in (await app.next()).vehicles) v.plate: v,
        };

        await live.play(live.polls[10]);
        final delta = await app.next();

        final after = await live.buses(box: route73Box);
        bool unchanged(LiveVehicle? old, LiveVehicle v) =>
            old != null &&
            old.recordedAt == v.recordedAt &&
            old.direction == v.direction &&
            old.lineId == v.lineId &&
            '${old.flags}' == '${v.flags}';
        final changed = {
          for (final v in after)
            if (!unchanged(before[v.plate], v)) v.plate,
        };
        expect(delta.isSnapshot, isFalse);
        expect(delta.serverTime, live.clock.now);
        expect(plates(delta.vehicles), changed);
        expect(delta.vehicles, isNotEmpty);
        expect(delta.vehicles.length, lessThan(after.length));
        expect(delta.removed, isEmpty);
        expect(
          delta.vehicles.where(
            (v) => v.recordedAt.isAfter(before[v.plate]!.recordedAt),
          ),
          isNotEmpty,
        );
      },
    );

    test(
      'when a bus leaves the box then its plate arrives in removed, and when '
      'every bus is forgotten they all do',
      () async {
        await live.replay(3);
        final whole = live.open()..subscribe(route73Box);
        final all = plates((await whole.next()).vehicles);
        final bus = (await live.buses(box: route73Box)).firstWhere(
          (v) => v.plate == 'LTZ1536',
        );
        final aroundBus = (
          bus.lat - 0.001,
          bus.lon - 0.0015,
          bus.lat + 0.001,
          bus.lon + 0.0015,
        );
        final near = live.open()..subscribe(aroundBus);
        expect(plates((await near.next()).vehicles), contains('LTZ1536'));

        // About 330 m north, one second after its last fix.
        await live.play(
          RecordedPoll(live.polls[3].fetched, live.polls[3].responseTimestamp, [
            for (final row in live.polls[3].rows)
              if (row[0] == 'LTZ1536')
                [
                  row[0],
                  row[1],
                  bus.recordedAt
                      .add(const Duration(seconds: 1))
                      .toIso8601String(),
                  '${bus.lat + 0.003}',
                  '${bus.lon}',
                  '0',
                  row[6],
                  row[7],
                ]
              else
                row,
          ]),
        );
        final left = await near.next();
        expect(left.isSnapshot, isFalse);
        expect(left.removed, contains('LTZ1536'));
        expect(plates(left.vehicles), isNot(contains('LTZ1536')));
        expect(await whole.next(), isA<LiveUpdate>());

        // Past VehicleStore.forgetAfter, with only old fixes to ingest.
        live.clock.advance(const Duration(minutes: 11));
        live.bods.current = live.polls[3];
        expect(await live.pollOnce(), PollOutcome.polled);
        final forgotten = await whole.next();
        expect(forgotten.isSnapshot, isFalse);
        expect(forgotten.vehicles, isEmpty);
        expect(forgotten.removed.toSet(), all);
      },
    );

    test(
      'when a new subscription is sent mid-stream then a fresh snapshot for '
      'the new box replaces the old one',
      () async {
        await live.replay(10);
        final app = live.open()..subscribe(route73Box);
        final route = await app.next();

        app.subscribe(angelBox);
        final angel = await app.next();
        app.subscribe(croydonBox);
        final croydon = await app.next();

        expect(angel.isSnapshot, isTrue);
        expect(angel.removed, isEmpty);
        expectInside(angel.vehicles, angelBox);
        expect(
          plates(angel.vehicles),
          plates(await live.buses(box: angelBox)),
        );
        expect(
          plates(angel.vehicles).length,
          lessThan(plates(route.vehicles).length),
        );
        expect(croydon.isSnapshot, isTrue);
        expect(croydon.vehicles, isEmpty);

        await live.play(live.polls[10]);
        final delta = await app.next();
        expect(delta.isSnapshot, isFalse);
        expect(delta.vehicles, isEmpty);
        expect(delta.removed, isEmpty);
      },
    );

    test(
      'when the app sends a burst of subscriptions then only the latest is '
      'answered, with one snapshot',
      () async {
        await live.replay(10);
        final app = live.open()..subscribe(route73Box);
        expect((await app.next()).isSnapshot, isTrue);

        for (var i = 0; i < 20; i++) {
          app.subscribe(i.isEven ? angelBox : route73Box);
        }
        app.subscribe(route73Box, lineIds: ['38']);
        final latest = await app.next();

        expect(latest.isSnapshot, isTrue);
        expect(plates(latest.vehicles), {'LTZ1355', 'LTZ1744'});
        expect(
          await app.updatesWithin(Limits.liveSnapshotSpacing * 3),
          isFalse,
        );
      },
    );

    test(
      'when a poll comes while a subscription is waiting then the poll '
      'answers it with a snapshot for the new box, not a delta',
      () async {
        // Spaced so widely that only the poll can answer the second
        // subscription.
        live.newPipeline(snapshotSpacing: const Duration(hours: 1));
        await live.replay(10);
        final app = live.open()..subscribe(route73Box);
        expect((await app.next()).isSnapshot, isTrue);

        app.subscribe(angelBox);
        await live.play(live.polls[10]);
        final answer = await app.next();

        expect(answer.isSnapshot, isTrue);
        expectInside(answer.vehicles, angelBox);
        expect(
          plates(answer.vehicles),
          plates(await live.buses(box: angelBox)),
        );
      },
    );
  });
}
