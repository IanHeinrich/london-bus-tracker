import 'dart:async';

import 'package:bustracker_core/bustracker_core.dart'
    show RouteLine, distanceMetres;
import 'package:bustracker_server/src/features/arrivals/arrivals_cache.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/features/network/route_shape_line.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/fake_clock.dart';
import '../support/fake_prediction_source.dart';
import '../support/live_app.dart';
import '../support/network_seed.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// A route 73 bus running inbound that only these tests report.
const _plate = 'LTZ9901';

/// When the bus's first fix in each test was recorded.
final DateTime _start = DateTime.utc(2026, 12, 6, 10);

/// How long after a fix was recorded its poll is fetched.
const _pollLag = Duration(seconds: 5);

void main() {
  final logs = recordLogs();

  withServerpod('Given a live bus that stops moving', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;
    late ReplayVehicleSource bods;
    late LivePoller poller;
    late FakePredictionSource tfl;
    late RouteLine line;
    late RouteStops route;

    setUp(() async {
      clock = FakeClock(_start);
      bods = ReplayVehicleSource();
      NetworkIndex.shared = NetworkIndex();
      // Streams here always subscribe at once.
      resetSharedState(clock: clock, delay: neverTimesOut);
      poller = replayPoller(bods);
      tfl = FakePredictionSource();
      ArrivalsCache.shared = ArrivalsCache(
        sourceFor: (_) => tfl,
        clock: clock.call,
      );
      final session = sessionBuilder.build();
      await seedNetwork(session);
      final shape = await storedShape(session, '73', RouteDirection.inbound);
      line = routeLineOrNull(shape.points)!;
      route = (await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.inbound,
      ))!;
      logs.records.clear();
    });

    /// Polls one fix of [_plate] recorded [after] the start at [s] along
    /// route 73 inbound, fetched [_pollLag] later or at [fetchedAfter] the
    /// start, keeping demand up as a watching app would.
    Future<void> report(
      Duration after,
      double s, {
      Duration? fetchedAfter,
    }) async {
      final recordedAt = _start.add(after);
      final fetched = fetchedAfter == null
          ? recordedAt.add(_pollLag)
          : _start.add(fetchedAfter);
      clock.now = fetched;
      await endpoints.live.lineVehicles(sessionBuilder, '73');
      final position = line.pointAt(s);
      bods.current = RecordedPoll(fetched, fetched, [
        [
          _plate,
          '73',
          recordedAt.toIso8601String(),
          '${position.lat}',
          '${position.lon}',
          '${line.headingAt(s).round()}',
          '2',
          null,
        ],
      ]);
      expect(
        await poller.pollOnce(sessionBuilder.build()),
        PollOutcome.polled,
      );
    }

    /// Polls a fix at [s] at each of [seconds] after the start.
    Future<void> standAt(double s, List<int> seconds) async {
      for (final second in seconds) {
        await report(Duration(seconds: second), s);
      }
    }

    Future<LiveVehicle> lineBus() async => (await endpoints.live.lineVehicles(
      sessionBuilder,
      '73',
    )).vehicles.singleWhere((v) => v.plate == _plate);

    LiveVehicle busIn(LiveUpdate update) =>
        update.vehicles.singleWhere((v) => v.plate == _plate);

    void expectStuckSince(LiveVehicle v, Duration after) {
      expect(v.flags, contains(LiveVehicleFlag.stuck));
      expect(v.stuckSince, _start.add(after));
    }

    void expectNotStuck(LiveVehicle v) {
      expect(v.flags, isNot(contains(LiveVehicleFlag.stuck)));
      expect(v.stuckSince, isNull);
    }

    /// A stream opened now, past its snapshot, and the bus in it.
    Future<(LiveApp, LiveVehicle)> openStream() async {
      final app = LiveApp(
        (subscriptions) =>
            endpoints.live.subscribe(sessionBuilder, subscriptions),
      );
      addTearDown(app.close);
      app.subscribe(route73Box, zoom: 13);
      final snapshot = await app.next();
      expect(snapshot.isSnapshot, isTrue);
      return (app, busIn(snapshot));
    }

    test(
      'when three fixes over 2 min lie within 15 m between two stops then '
      'the stream, the line\'s buses and the next stop\'s arrivals mark it '
      'stuck since its first still fix, and a poll with no new fix sends no '
      'change',
      () async {
        final s = _betweenStops(line, route.stopS);
        await standAt(s, [0, 60]);
        final (app, before) = await openStream();
        expectNotStuck(before);

        await report(const Duration(seconds: 120), s);
        final delta = await app.next();

        expect(delta.isSnapshot, isFalse);
        expectStuckSince(busIn(delta), Duration.zero);
        expectStuckSince(await lineBus(), Duration.zero);

        final next = route.stopS.indexWhere((stop) => stop != null && stop > s);
        final naptanId = route.stops[next].naptanId;
        tfl.stops[naptanId] = [
          prediction(
            _plate,
            naptanId,
            now: clock.now,
            inTime: const Duration(minutes: 3),
            direction: TravelDirection.inbound,
            destination: 'Oxford Circus',
          ),
        ];
        final arrival = (await endpoints.arrivals.atStop(
          sessionBuilder,
          naptanId,
        )).arrivals.single;
        expect(arrival.plate, _plate);
        expectStuckSince(arrival.vehicle!, Duration.zero);

        await report(
          const Duration(seconds: 120),
          s,
          fetchedAfter: const Duration(seconds: 135),
        );
        final unchanged = await app.next();

        expect(unchanged.vehicles, isEmpty);
        expectStuckSince(await lineBus(), Duration.zero);
      },
    );

    final stands = <(String, List<int>, bool)>[
      ('two fixes span 3 min', [0, 180], false),
      ('three fixes span only 90 s', [0, 45, 90], false),
      (
        'a bus reports the same spot every 15 s for 3 min',
        [for (var second = 0; second <= 180; second += 15) second],
        true,
      ),
    ];
    for (final (situation, seconds, stuck) in stands) {
      test(
        'when $situation then the bus is '
        '${stuck ? 'marked stuck since its first fix' : 'not marked'}',
        () async {
          await standAt(_betweenStops(line, route.stopS), seconds);

          if (stuck) {
            expectStuckSince(await lineBus(), Duration.zero);
          } else {
            expectNotStuck(await lineBus());
          }
        },
      );
    }

    test(
      'when the feed repeats a fix then it does not count as another, and '
      'the next new fix marks the bus',
      () async {
        final s = _betweenStops(line, route.stopS);
        await standAt(s, [0, 120]);
        await report(
          const Duration(seconds: 120),
          s,
          fetchedAfter: const Duration(seconds: 135),
        );

        expectNotStuck(await lineBus());

        await report(const Duration(seconds: 150), s);

        expectStuckSince(await lineBus(), Duration.zero);
      },
    );

    test(
      'when a stuck bus moves 20 m then it stays marked, and when it moves '
      '30 m then the stream unmarks it',
      () async {
        final s = _betweenStops(line, route.stopS);
        await standAt(s, [0, 60, 120]);
        final (app, before) = await openStream();
        expectStuckSince(before, Duration.zero);

        await report(const Duration(seconds: 150), s + 20);

        expectStuckSince(busIn(await app.next()), Duration.zero);

        await report(const Duration(seconds: 180), s + 30);

        expectNotStuck(busIn(await app.next()));
        expectNotStuck(await lineBus());
      },
    );

    test(
      'when the bus stands within 30 m of a stop then it is not marked',
      () async {
        final placed = [for (final stop in route.stopS) ?stop];
        final s = placed[placed.length ~/ 2] + 10;
        await standAt(s, [0, 60, 120]);

        final bus = await lineBus();
        expect(bus.direction, RouteDirection.inbound);
        expect(
          placed.any((stop) => (bus.s! - stop).abs() <= 30),
          isTrue,
          reason: 'the bus is drawn ${bus.s} m along, not by a stop',
        );
        expectNotStuck(bus);
      },
    );

    test(
      'when the bus stands within 150 m of an end of the route, away from '
      'its stops, then it is not marked',
      () async {
        await standAt(_nearAnEnd(line, route.stopS), [0, 60, 120]);

        final bus = await lineBus();
        expect(bus.direction, RouteDirection.inbound);
        expect(
          bus.s! < 150 || bus.s! > line.length - 150,
          isTrue,
          reason: 'the bus is drawn ${bus.s} m along, not by an end',
        );
        expectNotStuck(bus);
      },
    );

    test(
      'when a stuck bus goes stale then the stream sends it stale and no '
      'longer stuck',
      () async {
        final s = _betweenStops(line, route.stopS);
        await standAt(s, [0, 60, 120]);
        final (app, before) = await openStream();
        expectStuckSince(before, Duration.zero);

        await report(
          const Duration(seconds: 120),
          s,
          fetchedAfter: const Duration(seconds: 215),
        );
        final bus = busIn(await app.next());

        expect(bus.flags, contains(LiveVehicleFlag.stale));
        expectNotStuck(bus);
      },
    );
  });
}

/// Metres along [line] halfway between two stops of [stopS] at least
/// 200 m apart, well away from either end, where the line runs straight
/// enough that 20 m and 30 m further along lie about that far off.
double _betweenStops(RouteLine line, List<double?> stopS) {
  final placed = [for (final stop in stopS) ?stop];
  for (var i = 0; i + 1 < placed.length; i++) {
    final mid = (placed[i] + placed[i + 1]) / 2;
    if (placed[i + 1] - placed[i] < 200) continue;
    if (mid < 300 || mid > line.length - 300) continue;
    final here = line.pointAt(mid);
    if (distanceMetres(here, line.pointAt(mid + 20)) > 19 &&
        distanceMetres(here, line.pointAt(mid + 30)) > 29) {
      return mid;
    }
  }
  fail('Route 73 inbound has no straight stretch between two stops');
}

/// Metres along [line] within 150 m of one of its ends and more than 60 m
/// from every stop of [stopS].
double _nearAnEnd(RouteLine line, List<double?> stopS) {
  final candidates = [
    for (var s = 20.0; s <= 130; s += 5) s,
    for (var s = line.length - 130; s <= line.length - 20; s += 5) s,
  ];
  for (final s in candidates) {
    if (stopS.every((stop) => stop == null || (stop - s).abs() > 60)) {
      return s;
    }
  }
  fail('Route 73 inbound has a stop near every point by its ends');
}
