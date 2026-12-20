import 'dart:math' as math;

import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/features/live/live_demand.dart';
import 'package:bustracker_server/src/features/live/live_endpoint.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/feeds/bods/vehicle_position_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/live_replay.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/until.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  final logs = recordLogs();

  withServerpod('Given the life of a live stream over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final live = LiveReplay(sessionBuilder, endpoints);

    setUp(() async {
      await live.start();
      logs.records.clear();
    });

    /// Expects demand to outlast the grace period by exactly nothing: polled
    /// at the end of it, idle a second later.
    Future<void> expectDemandLapses() async {
      live.bods.current = live.polls.first;
      live.clock.advance(LiveDemand.defaultGrace);
      expect(await live.pollOnce(), PollOutcome.polled);
      live.clock.advance(const Duration(seconds: 1));
      expect(await live.pollOnce(), PollOutcome.noDemand);
    }

    test(
      'when a stream is open then the feed is polled for as long as it stays '
      'open, and not after the grace period once it closes',
      () async {
        live.bods.current = live.polls.first;
        expect(await live.pollOnce(), PollOutcome.noDemand);

        final app = live.open()..subscribe(route73Box);
        expect((await app.next()).isSnapshot, isTrue);
        expect(await live.pollOnce(), PollOutcome.polled);
        live.clock.advance(const Duration(minutes: 10));
        expect(await live.pollOnce(), PollOutcome.polled);
        expect((await app.next()).isSnapshot, isFalse);

        await app.close();
        live.clock.advance(LiveDemand.defaultGrace);
        expect(await live.pollOnce(), PollOutcome.polled);
        live.clock.advance(const Duration(seconds: 1));
        expect(await live.pollOnce(), PollOutcome.noDemand);
        live.clock.advance(const Duration(minutes: 10));
        expect(await live.pollOnce(), PollOutcome.noDemand);
        expect(live.bods.fetches, 3);
      },
    );

    test(
      'when the process is at its stream cap then a further stream is '
      'refused, taking no place and holding no demand, and a closed one '
      'frees its place',
      () async {
        live.newPipeline(maxStreams: 2);
        final first = live.open()..subscribe(angelBox);
        final second = live.open()..subscribe(angelBox);
        expect((await first.next()).isSnapshot, isTrue);
        expect((await second.next()).isSnapshot, isTrue);

        final refused = live.open()..subscribe(angelBox);
        await expectLater(
          refused.next(),
          throwsA(isA<TooManyStreamsException>()),
        );

        await first.close();
        final third = live.open()..subscribe(angelBox);
        expect((await third.next()).isSnapshot, isTrue);
        final refusedAgain = live.open()..subscribe(angelBox);
        await expectLater(
          refusedAgain.next(),
          throwsA(isA<TooManyStreamsException>()),
        );

        await second.close();
        await third.close();
        await expectDemandLapses();
      },
    );

    test(
      'when one stream sends a box the server refuses then only that stream '
      'ends, and the others go on receiving deltas',
      () async {
        await live.replay(10);
        final good = live.open()..subscribe(route73Box);
        expect((await good.next()).isSnapshot, isTrue);

        final bad = live.open()..subscribe((51.6, -0.1, 51.5, 0));
        await expectLater(
          bad.next(),
          throwsA(isA<InvalidBoundsException>()),
        );
        final tooBig = live.open()..subscribe((51, -1, 52, 1));
        await expectLater(
          tooBig.next(),
          throwsA(isA<InvalidBoundsException>()),
        );

        await live.play(live.polls[10]);
        final delta = await good.next();
        expect(delta.isSnapshot, isFalse);
        expect(delta.vehicles, isNotEmpty);
        expect(
          logs.records.where((r) => r.severity == LogLevel.error),
          isEmpty,
        );
      },
    );

    test(
      'when the feed keeps failing then deltas still come, flagging buses '
      'stale and then removing them once forgotten',
      () async {
        await live.replay(3);
        final app = live.open()..subscribe(route73Box);
        final fresh = (await app.next()).vehicles.firstWhere(
          (v) => v.flags.isEmpty,
        );
        live.bods.failure = Exception('BODS is down');

        live.clock.now = fresh.recordedAt.add(const Duration(seconds: 100));
        expect(await live.pollOnce(), PollOutcome.failed);
        final stale = await app.next();
        live.clock.now = fresh.recordedAt.add(
          const Duration(minutes: 10, seconds: 1),
        );
        expect(await live.pollOnce(), PollOutcome.failed);
        final forgotten = await app.next();

        expect(stale.isSnapshot, isFalse);
        expect(
          stale.serverTime,
          fresh.recordedAt.add(const Duration(seconds: 100)),
        );
        final flagged = stale.vehicles.firstWhere(
          (v) => v.plate == fresh.plate,
        );
        expect(flagged.flags, contains(LiveVehicleFlag.stale));
        expect(flagged.recordedAt, fresh.recordedAt);
        expect(stale.removed, isEmpty);
        expect(forgotten.removed, contains(fresh.plate));
        expect(plates(forgotten.vehicles), isNot(contains(fresh.plate)));
      },
    );

    test(
      'when a stream fails on a refused box then it gives back its place '
      'under the cap and its hold on demand',
      () async {
        live.newPipeline(maxStreams: 1);
        final app = live.open()..subscribe(angelBox);
        expect((await app.next()).isSnapshot, isTrue);
        app.subscribe((51.6, -0.1, 51.5, 0));
        await expectLater(app.next(), throwsA(isA<InvalidBoundsException>()));

        await expectDemandLapses();
        final next = live.open()..subscribe(angelBox);
        expect((await next.next()).isSnapshot, isTrue);
      },
    );

    test(
      'when a stream fails unexpectedly then the failure is logged, the '
      'stream ends, and another open stream goes on',
      () async {
        await live.replay(10);
        final failing = live.open()..subscribe(angelBox);
        final other = live.open()..subscribe(route73Box);
        expect((await failing.next()).isSnapshot, isTrue);
        expect((await other.next()).isSnapshot, isTrue);

        live.clock.failNext = StateError('Something unexpected');
        failing.subscribe(route73Box);
        await expectLater(failing.next(), throwsA(isA<StateError>()));
        await until(
          () => logs.records.any(
            (r) =>
                r.severity == LogLevel.error &&
                r.message == 'Live stream failed' &&
                r.exception is StateError,
          ),
        );

        await live.play(live.polls[10]);
        final delta = await other.next();
        expect(delta.isSnapshot, isFalse);
        expect(delta.vehicles, isNotEmpty);
      },
    );

    test(
      'when a stream sends no subscription then it holds no demand and is '
      'closed after the timeout, giving back its place',
      () async {
        live.newPipeline(maxStreams: 2);
        final silent = live.open();
        final subscribed = live.open()..subscribe(angelBox);
        expect((await subscribed.next()).isSnapshot, isTrue);
        await subscribed.close();
        await until(() => live.timeouts.length == 2);
        await expectDemandLapses();

        live.timeouts[0].complete();
        await silent.expectEnded();
        live.timeouts[1].complete();

        final again = live.open()..subscribe(angelBox);
        final another = live.open()..subscribe(angelBox);
        expect((await again.next()).isSnapshot, isTrue);
        expect((await another.next()).isSnapshot, isTrue);
        await until(() => live.timeouts.length == 4);
        live.timeouts[2].complete();
        live.bods.current = live.polls[1];
        live.clock.now = live.polls[1].fetched;
        expect(await live.pollOnce(), PollOutcome.polled);
        expect((await again.next()).isSnapshot, isFalse);
      },
    );

    test(
      'when every stream place is taken over 9,000 buses then one poll reaches '
      'them all, each with the nearest buses up to the cap',
      () async {
        final source = _SyntheticSource(live.clock.now, count: 9000);
        final busy = replayPoller(source);
        final apps = [
          for (var i = 0; i < LivePipeline.defaultMaxStreams; i++)
            live.open()..subscribe((
              51.40 + i * 0.0005,
              -0.25 + i * 0.0005,
              51.599 + i * 0.0005,
              0.049 + i * 0.0005,
            )),
        ];
        for (final app in apps) {
          expect((await app.next()).vehicles, isEmpty);
        }

        expect(await live.pollOnce(busy), PollOutcome.polled);
        final deltas = await Future.wait([for (final a in apps) a.next()]);

        for (final delta in deltas) {
          expect(delta.isSnapshot, isFalse);
          expect(delta.vehicles, hasLength(LiveEndpoint.maxVehicles));
          expect(delta.truncated, isTrue);
        }

        // The first app's box is centred on 51.4995, -0.1005.
        double fromCentre(double lat, double lon) => math.sqrt(
          math.pow(lat - 51.4995, 2) +
              math.pow((lon + 0.1005) * math.cos(51.4995 * math.pi / 180), 2),
        );
        final listed = {for (final v in deltas.first.vehicles) v.plate};
        final fixes = (await source.fetch()).fixes;
        double distance(VehicleFix f) =>
            fromCentre(f.position.lat, f.position.lon);
        final furthestListed = fixes
            .where((f) => listed.contains(f.plate))
            .map(distance)
            .reduce(math.max);
        final nearestLeftOut = fixes
            .where((f) => !listed.contains(f.plate))
            .map(distance)
            .reduce(math.min);
        expect(furthestListed, lessThan(nearestLeftOut));
      },
    );
  });
}

/// A feed of [count] buses spread over a 0.2° by 0.3° patch of central
/// London on lines with no stored shape, every fix recorded at
/// [recordedAt].
class _SyntheticSource implements VehiclePositionSource {
  const _SyntheticSource(this.recordedAt, {required this.count});

  final int count;
  final DateTime recordedAt;

  @override
  Future<VehicleBatch> fetch() async {
    final random = math.Random(1);
    return VehicleBatch(
      responseTimestamp: recordedAt,
      fixes: [
        for (var i = 0; i < count; i++)
          VehicleFix(
            plate: 'SYN$i',
            lineId: 'syn${i % 200}',
            lineName: 'SYN${i % 200}',
            position: GeoPoint(
              51.40 + random.nextDouble() * 0.2,
              -0.25 + random.nextDouble() * 0.3,
            ),
            recordedAt: recordedAt,
            bearing: random.nextDouble() * 360,
          ),
      ],
    );
  }
}
