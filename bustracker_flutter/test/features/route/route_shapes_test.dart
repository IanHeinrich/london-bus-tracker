import 'dart:async';
import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/route_shape_store.dart';
import 'package:bustracker_flutter/ui/common/busy_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/live_route.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// The key line [lineId]'s outbound shape is stored under.
String _keyOf(String lineId) =>
    RouteShapeStore.storageKey(lineId, RouteDirection.outbound);

/// The stored shapes' keys in [stored], least recently used first.
List<String> _indexIn(Map<String, Object> stored) =>
    (jsonDecode(stored[RouteShapeStore.indexKey]! as String) as List)
        .cast<String>();

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
  });

  Future<void> start(
    WidgetTester tester, {
    Map<String, Object>? preferences,
  }) => pumpApp(
    tester,
    client: client,
    clock: clock,
    preferences: preferences,
  );

  /// [count] buses on route 73's line, each on a line of its own.
  List<LiveVehicle> manyLines(int count, DateTime now) => [
    for (var i = 0; i < count; i++)
      onRoute('B$i', 100.0 + i, now, lineId: 'l$i'),
  ];

  testWidgets('on Nearby, buses on many lines ask for their shapes a few at '
      'a time: at most 6 at once and 20 to start, the rest as the allowance '
      'refills, with no busy notice', (tester) async {
    for (var i = 0; i < 40; i++) {
      client.network.addRoute('l$i', liveRoute);
    }
    final hold = Completer<void>();
    client.network.allShapesHold = hold.future;
    await start(tester);
    final now = clock.now;
    client.live.latest.send(snapshot(now, manyLines(40, now)));
    await tester.pump();

    expect(client.network.shapeRequests, hasLength(6));

    hold.complete();
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.network.shapeRequests, hasLength(20));
    expect(client.network.maxShapesInFlight, 6);
    expect(find.text(BusyNotice.text), findsNothing);

    await advance(tester, clock, const Duration(seconds: 9));
    final later = clock.now;
    client.live.latest.send(delta(later, vehicles: manyLines(40, later)));
    await advance(tester, clock, const Duration(seconds: 1));
    // One more a second over the 10 s since the first 20.
    expect(client.network.shapeRequests, hasLength(30));
  });

  testWidgets('opening a stop asks only for its lines\' shapes, at most 6 at '
      'once', (tester) async {
    final lineIds = [for (var i = 0; i < 9; i++) 'l$i'];
    client.network.addStop(
      'stop',
      'Busy Corner',
      lat: 51.5150,
      lon: -0.1278,
      lines: lineIds,
    );
    for (final id in lineIds) {
      client.network
        ..addLine(id)
        ..addRoute(id, liveRoute);
    }
    final hold = Completer<void>();
    client.network.allShapesHold = hold.future;
    await start(tester);
    expect(client.network.shapeRequests, isEmpty);

    focusService().push(const StopFocus('stop'));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.network.shapesInFlight, 6);
    hold.complete();
    await advance(tester, clock, const Duration(seconds: 1));

    expect(client.network.maxShapesInFlight, 6);
    expect(
      client.network.shapeRequests.map((r) => r.lineId).toSet(),
      lineIds.toSet(),
    );
  });

  testWidgets('a busy answer on route shapes is quiet and holds off only '
      'the network data: a stop opened then still asks for its arrivals, and '
      'says the app is busy for its details', (tester) async {
    client.network.addRoute('73', liveRoute);
    client.network.shapeError = RateLimitedException(
      message: 'Slow down',
      retryAfterSeconds: 60,
    );
    client.network.addStop('stop', 'Busy Corner', lat: 51.5150, lon: -0.1278);
    await start(tester);
    final now = clock.now;
    client.live.latest.send(snapshot(now, [onRoute('LX1', 100, now)]));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.network.shapeRequests, hasLength(1));
    expect(find.text(BusyNotice.text), findsNothing);

    focusService().push(const StopFocus('stop'));
    await advance(tester, clock, const Duration(seconds: 1));

    expect(client.arrivals.stopRequests, contains('stop'));
    expect(client.network.stopRequests, isEmpty);
    expect(find.text(BusyNotice.text), findsOneWidget);
  });

  testWidgets('route shapes are fetched once per line and direction, and a '
      'later start reuses the stored copy', (tester) async {
    client.network.addRoute('73', liveRoute);
    client.network.addRoute('73', liveRoute, direction: RouteDirection.inbound);
    await start(tester);
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        onRoute('LX1', 100, now),
        onRoute('LX2', 300, now),
        onRoute('LX3', 500, now, direction: RouteDirection.inbound),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    final later = clock.now;
    client.live.latest.send(
      delta(later, vehicles: [onRoute('LX1', 120, later)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    expect(
      client.network.shapeRequests.map(
        (r) => (r.lineId, r.direction, r.knownVersion),
      ),
      unorderedEquals([
        ('73', RouteDirection.outbound, null),
        ('73', RouteDirection.inbound, null),
      ]),
    );
    final stored = await storedPreferences();
    expect(
      stored.keys,
      containsAll([
        RouteShapeStore.storageKey('73', RouteDirection.outbound),
        RouteShapeStore.storageKey('73', RouteDirection.inbound),
      ]),
    );

    // The next start: the server still has v1, so it answers null.
    client = FakeClient()..network.addRoute('73', liveRoute);
    await start(tester, preferences: stored);
    final again = clock.now;
    // The fix is off the line, so a bus drawn on the line was placed by
    // the stored shape.
    client.live.latest.send(
      snapshot(again, [
        onRoute('LX1', 400, again, fix: const LatLng(51.5110, -0.1250)),
      ]),
    );
    // Long enough for the bus to move from its fix onto the shape.
    await advance(tester, clock, const Duration(seconds: 3));

    expect(client.network.shapeRequests, hasLength(1));
    expect(client.network.shapeRequests.single.knownVersion, 'v1');
    expectDrawnAt(tester, 'LX1', alongRoute(400));
  });

  testWidgets('a stored shape that gives no route is fetched again whole, '
      'and the bus still runs on the line', (tester) async {
    client.network.addRoute('73', liveRoute);
    // The server's version, but a single point: no route can be made of it.
    await start(
      tester,
      preferences: {
        RouteShapeStore.storageKey('73', RouteDirection.outbound): jsonEncode(
          {'v': 'v1', 'p': '??'},
        ),
      },
    );
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        onRoute('LX1', 400, now, fix: const LatLng(51.5110, -0.1250)),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 3));

    expect(client.network.shapeRequests.map((r) => r.knownVersion), [
      'v1',
      null,
    ]);
    expectDrawnAt(tester, 'LX1', alongRoute(400));
  });

  for (final (name, lineIds) in [
    (
      'a shape stored when the device is full drops the least recently used',
      ['l0'],
    ),
    (
      'two shapes stored at once both stay in the index, and the two oldest go',
      ['l0', 'l1'],
    ),
  ]) {
    testWidgets(name, (tester) async {
      final oldKeys = [
        for (var i = 0; i < RouteShapeStore.maxStored; i++) _keyOf('old$i'),
      ];
      for (final id in lineIds) {
        client.network.addRoute(id, liveRoute);
      }
      await start(
        tester,
        preferences: {
          RouteShapeStore.indexKey: jsonEncode(oldKeys),
          for (final key in oldKeys) key: 'stored',
        },
      );
      final now = clock.now;
      client.live.latest.send(
        snapshot(now, [
          for (final id in lineIds) onRoute('BUS-$id', 100, now, lineId: id),
        ]),
      );
      await advance(tester, clock, const Duration(seconds: 1));

      final stored = await storedPreferences();
      final newKeys = [for (final id in lineIds) _keyOf(id)];
      final kept = oldKeys.skip(lineIds.length);
      final index = _indexIn(stored);
      expect(index.take(kept.length), kept);
      expect(index.skip(kept.length), unorderedEquals(newKeys));
      expect(stored.keys, containsAll([...kept, ...newKeys]));
      for (final dropped in oldKeys.take(lineIds.length)) {
        expect(stored.containsKey(dropped), isFalse, reason: dropped);
      }
    });
  }

  testWidgets('a stored shape that is used again outlasts ones stored after '
      'it', (tester) async {
    final used = _keyOf('73');
    final oldKeys = [
      used,
      for (var i = 1; i < RouteShapeStore.maxStored; i++) _keyOf('old$i'),
    ];
    client.network
      ..addRoute('73', liveRoute)
      ..addRoute('l0', liveRoute);
    await start(
      tester,
      preferences: {
        RouteShapeStore.indexKey: jsonEncode(oldKeys),
        for (final key in oldKeys) key: 'stored',
        used: StoredShape('v1', [
          for (final point in liveRoute)
            GeoPoint(point.latitude, point.longitude),
        ]).encode(),
      },
    );
    final now = clock.now;
    client.live.latest.send(snapshot(now, [onRoute('LX1', 100, now)]));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.network.shapeRequests.single.knownVersion, 'v1');

    final later = clock.now;
    client.live.latest.send(
      delta(later, vehicles: [onRoute('LX2', 200, later, lineId: 'l0')]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    final stored = await storedPreferences();
    expect(_indexIn(stored), [...oldKeys.skip(2), used, _keyOf('l0')]);
    expect(stored.containsKey(used), isTrue);
    expect(stored.containsKey(oldKeys[1]), isFalse);
  });

  testWidgets('a shape that fails to load is asked for again after a '
      'growing wait, not on every update', (tester) async {
    client.network.shapeError = Exception('network endpoint down');
    await start(tester);
    final stream = client.live.latest;

    Future<void> deltaAfter(Duration wait) async {
      await advance(tester, clock, wait);
      final now = clock.now;
      stream.send(delta(now, vehicles: [onRoute('LX1', 100, now)]));
      await tester.pump(Duration.zero);
    }

    final now = clock.now;
    stream.send(snapshot(now, [onRoute('LX1', 100, now)]));
    await tester.pump(Duration.zero);
    expect(client.network.shapeRequests, hasLength(1));

    // Updates every 11 s: the next request waits 30 s, the one after 60 s.
    await deltaAfter(const Duration(seconds: 11));
    await deltaAfter(const Duration(seconds: 11));
    expect(client.network.shapeRequests, hasLength(1));
    await deltaAfter(const Duration(seconds: 11));
    expect(client.network.shapeRequests, hasLength(2));
    for (var i = 0; i < 5; i++) {
      await deltaAfter(const Duration(seconds: 11));
    }
    expect(client.network.shapeRequests, hasLength(2));
    await deltaAfter(const Duration(seconds: 11));
    expect(client.network.shapeRequests, hasLength(3));

    // Back up: the shape loads and is not asked for again.
    client.network.shapeError = null;
    client.network.addRoute('73', liveRoute);
    for (var i = 0; i < 12; i++) {
      await deltaAfter(const Duration(seconds: 11));
    }
    expect(client.network.shapeRequests, hasLength(4));
    expectDrawnAt(tester, 'LX1', alongRoute(100));
  });

  testWidgets('stops are asked for only for a line whose shape loaded, once '
      'each', (tester) async {
    client.network.addRoute('73', liveRoute);
    await start(tester);
    final now = clock.now;
    final noShape = onRoute('LX9', 50, now, v: 5, lineId: '12');
    client.live.latest.send(
      snapshot(now, [
        onRoute('LX3', 100, now, v: 5),
        onRoute('LX4', 400, now, v: 5),
        noShape,
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    client.live.latest.send(
      delta(clock.now, vehicles: [onRoute('LX3', 105, clock.now, v: 5)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    expect(client.network.shapeRequests.map((r) => r.lineId).toSet(), {
      '73',
      '12',
    });
    expect(client.network.routeStopsRequests, [
      ('73', RouteDirection.outbound),
    ]);
  });
}
