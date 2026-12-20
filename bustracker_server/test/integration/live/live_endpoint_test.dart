import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, distanceMetres;
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/feeds/bods/bods_siri_vm_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/live_replay.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Route 73 buses whose fixes were hours old in every poll: parked.
const _parked = {'LTZ1539', 'LTZ1590', 'LTZ1206', 'LTZ1326'};

/// N73 buses, all parked on this Sunday morning.
const _nightParked = {'LTZ1523', 'LTZ1817', 'LTZ1827'};

void main() {
  recordLogs();

  withServerpod('Given the live endpoint over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final live = LiveReplay(sessionBuilder, endpoints);

    setUp(live.start);

    /// The first message of a stream opened on [box], which is then closed.
    Future<LiveUpdate> firstSent(Box box) async {
      final app = live.open()..subscribe(box);
      final update = await app.next();
      await app.close();
      return update;
    }

    test(
      'when buses have been polled then route 73 buses inside the box are '
      'listed and none outside it',
      () async {
        await live.replay(10);

        final route = await firstSent(route73Box);
        final angel = (await firstSent(angelBox)).vehicles;
        final croydon = await firstSent(croydonBox);

        final on73 = route.vehicles.where((v) => v.lineId == '73');
        expect(on73.length, greaterThanOrEqualTo(10));
        expectInside(route.vehicles, route73Box);
        expect(angel, isNotEmpty);
        expectInside(angel, angelBox);
        expect(plates(route.vehicles), containsAll(plates(angel)));
        expect(angel.length, lessThan(route.vehicles.length));
        expect(croydon.vehicles, isEmpty);
        expect(route.truncated, isFalse);
        expect(route.serverTime, live.clock.now);
      },
    );

    test(
      'when filtering by line then only that line comes back, and a line '
      'with no stored shape is listed at its raw position, off route',
      () async {
        await live.replay(10);

        final line38 = (await live.line('38')).vehicles;
        final line73 = (await live.line('73')).vehicles;

        expect(plates(line38), {'LTZ1355', 'LTZ1744'});
        expect(line73, isNotEmpty);
        expect(line73.map((v) => v.lineId).toSet(), {'73'});
        final row = live.polls[9].rows.lastWhere((r) => r[0] == 'LTZ1355');
        final bus = vehicle(line38, 'LTZ1355')!;
        expect(bus.lineId, '38');
        expect(bus.lat, double.parse(row[3]!));
        expect(bus.lon, double.parse(row[4]!));
        expect(bus.s, isNull);
        expect(bus.v, isNull);
        expect(bus.heading, double.parse(row[5]!));
        expect(bus.direction, RouteDirection.outbound);
        expect(bus.flags, contains(LiveVehicleFlag.offRoute));
      },
    );

    test(
      'when a bus has only hours-old fixes then it is never listed',
      () async {
        final seen = await live.replay(live.polls.length);

        for (final s in seen) {
          expect(
            plates(s).intersection({..._parked, ..._nightParked}),
            isEmpty,
          );
        }
        expect(
          live.polls.first.rows.map((r) => r[0]),
          containsAll({..._parked, ..._nightParked}),
        );
      },
    );

    test(
      'when a bus moves along its route then s increases over polls and the '
      'direction matches its DirectionRef',
      () async {
        final seen = await live.replay(live.polls.length);

        for (final (plate, direction) in [
          ('LTZ1536', RouteDirection.outbound),
          ('LTZ1209', RouteDirection.inbound),
        ]) {
          final byFix = <DateTime, LiveVehicle>{};
          for (final v in seen.map((s) => vehicle(s, plate)).nonNulls) {
            byFix[v.recordedAt] = v;
          }
          expect(byFix.length, greaterThanOrEqualTo(4), reason: plate);
          final ordered = byFix.values.toList()
            ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
          for (final v in ordered) {
            expect(v.direction, direction, reason: plate);
            expect(v.flags, isNot(contains(LiveVehicleFlag.offRoute)));
            expect(v.s, isNotNull);
            expect(v.heading, isNotNull);
          }
          for (var i = 1; i < ordered.length; i++) {
            expect(
              ordered[i].s,
              greaterThan(ordered[i - 1].s!),
              reason: '$plate fix $i',
            );
          }
          expect(ordered.last.s! - ordered.first.s!, greaterThan(200));
          expect(ordered.last.v, greaterThan(0));
        }
      },
    );

    test(
      'when time passes with no new fix then the bus is flagged stale, and '
      'after ten minutes unseen it is gone',
      () async {
        final last = (await live.replay(3)).last;
        final fresh = last.firstWhere(
          (v) =>
              live.clock.now.difference(v.recordedAt) <
              const Duration(seconds: 60),
        );
        expect(fresh.flags, isNot(contains(LiveVehicleFlag.stale)));

        live.clock.advance(const Duration(seconds: 100));
        final later = await live.buses();

        expect(
          vehicle(later, fresh.plate)?.flags,
          contains(LiveVehicleFlag.stale),
        );

        live.clock.now = fresh.recordedAt.add(const Duration(minutes: 10));
        expect(vehicle(await live.buses(), fresh.plate), isNotNull);

        live.clock.advance(const Duration(seconds: 1));
        expect(vehicle(await live.buses(), fresh.plate), isNull);
        live.clock.advance(const Duration(minutes: 5));
        expect(await live.buses(), isEmpty);
      },
    );

    for (final (problem, box) in [
      ...invalidBoxes,
      ('not all numbers', nanBox),
    ]) {
      test('when a box is $problem then the stream is refused', () async {
        final app = live.open()..subscribe(box);

        await expectLater(app.next(), throwsA(isA<InvalidBoundsException>()));
      });
    }

    test(
      'when polling a real recorded BODS response then fresh route 73 buses '
      'are listed on their route and stale ones are not',
      () async {
        final gz = File(
          'test/fixtures/bods/siri_vm_tfl_sample.xml.gz',
        ).readAsBytesSync();
        final poller = LivePoller(
          LivePipeline.shared,
          sourceFor: (key) => BodsSiriVmSource(
            MockClient(
              (_) async => http.Response.bytes(
                gz,
                200,
                headers: {'content-encoding': 'gzip'},
              ),
            ),
            apiKey: key,
          ),
          readApiKey: (_) => testApiKey,
          instanceId: 'test-instance',
        );
        // The response was built at 09:48:24.115 and fetched 8 s later.
        live.clock.now = DateTime.utc(2026, 12, 6, 9, 48, 32, 115);
        await live.line('73');

        expect(await live.pollOnce(poller), PollOutcome.polled);

        final route = await live.buses();
        expect(plates((await live.line('73')).vehicles), {
          'LTZ1536',
          'LTZ1207',
          'LTZ1832',
          'LTZ1531',
          'LTZ1743',
          'LTZ1742',
          'LTZ1822',
        });
        expect(plates((await live.line('38')).vehicles), {'LTZ1355'});
        final bus = vehicle(route, 'LTZ1536')!;
        expect(bus.direction, RouteDirection.outbound);
        expect(bus.flags, isEmpty);
        expect(bus.recordedAt, DateTime.utc(2026, 12, 6, 9, 48, 18));
        expect(bus.destination, 'Stoke Newington Common');
        expect(
          distanceMetres(
            GeoPoint(bus.lat, bus.lon),
            const GeoPoint(51.534111, -0.10545),
          ),
          lessThan(30),
        );
        expect(bus.heading, inInclusiveRange(0, 360));
        final stale = vehicle(route, 'LTZ1822')!;
        expect(stale.flags, contains(LiveVehicleFlag.stale));
      },
    );

    /// [poll] with [plate]'s row changed by [edit].
    RecordedPoll editedPoll(
      RecordedPoll poll,
      String plate,
      List<String?> Function(List<String?> row) edit,
    ) => RecordedPoll(poll.fetched, poll.responseTimestamp, [
      for (final row in poll.rows) row[0] == plate ? edit(row) : row,
    ]);

    test(
      'when a fix is recorded well ahead of the server clock then it is '
      'dropped, and the bus is tracked from its next real fix',
      () async {
        final first = live.polls.first;
        final ahead = first.fetched.add(const Duration(hours: 1));
        live.clock.now = first.fetched;
        await live.line('73');
        live.bods.current = editedPoll(
          first,
          'LTZ1536',
          (row) => [...row.take(2), ahead.toIso8601String(), ...row.skip(3)],
        );
        expect(await live.pollOnce(), PollOutcome.polled);

        expect(vehicle(await live.buses(), 'LTZ1536'), isNull);

        final seen = await live.replay(10, from: 1);
        final bus = vehicle(seen.last, 'LTZ1536')!;
        expect(bus.recordedAt.isBefore(live.clock.now), isTrue);
        expect(bus.flags, isNot(contains(LiveVehicleFlag.stale)));
      },
    );

    test(
      'when a matched bus is far off its route line then it is drawn at its '
      'reported position and bearing, with no s or v',
      () async {
        await live.replay(3);
        final poll = live.polls[3];
        final row = poll.rows.lastWhere((r) => r[0] == 'LTZ1536');
        final lat = double.parse(row[3]!) + 0.003; // about 330 m north
        live.clock.now = poll.fetched;
        await live.line('73');
        live.bods.current = editedPoll(poll, 'LTZ1536', (r) {
          final next = DateTime.parse(
            r[2]!,
          ).add(const Duration(seconds: 1)).toIso8601String();
          return [r[0], r[1], next, '$lat', r[4], '45', r[6], r[7]];
        });
        expect(await live.pollOnce(), PollOutcome.polled);

        final bus = vehicle(await live.buses(), 'LTZ1536')!;
        expect(bus.flags, contains(LiveVehicleFlag.offRoute));
        expect(bus.lat, lat);
        expect(bus.lon, double.parse(row[4]!));
        expect(bus.heading, 45);
        expect(bus.s, isNull);
        expect(bus.v, isNull);
        expect(bus.direction, RouteDirection.outbound);
      },
    );

    test(
      'when a bus turns round at the terminus then its direction follows the '
      'new DirectionRef and s and v restart',
      () async {
        // LTZ1743 reaches Oxford Circus inbound and leaves outbound with the
        // fix recorded at 09:49:08 (poll 5).
        final seen = await live.replay(live.polls.length);
        LiveVehicle at(int poll) => vehicle(seen[poll], 'LTZ1743')!;

        final arriving = at(4);
        expect(arriving.direction, RouteDirection.inbound);
        expect(arriving.s, greaterThan(8000));

        final leaving = at(5);
        expect(leaving.recordedAt, DateTime.utc(2026, 12, 6, 9, 49, 8));
        expect(leaving.direction, RouteDirection.outbound);
        expect(leaving.s, lessThan(200));
        expect(leaving.v, 0);

        final later = at(live.polls.length - 1);
        expect(later.direction, RouteDirection.outbound);
        expect(later.s, greaterThan(leaving.s!));
      },
    );
  });
}
