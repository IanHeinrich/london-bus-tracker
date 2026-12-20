import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/live_route.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
  });

  Future<void> start(WidgetTester tester) =>
      pumpApp(tester, client: client, clock: clock);

  testWidgets('the map subscribes to its view grown by half its size on '
      'each side, and a snapshot shows its buses where they are', (
    tester,
  ) async {
    client.network.addRoute('73', liveRoute);
    await start(tester);

    expect(client.live.streams, hasLength(1));
    final stream = client.live.latest;
    expect(stream.subscriptions, hasLength(1));
    final subscription = stream.subscriptions.single;
    final bounds = mapCamera(tester).visibleBounds;
    final latHalf = bounds.north - bounds.south;
    final lonHalf = bounds.east - bounds.west;
    expect(subscription.minLat, closeTo(bounds.south - latHalf / 2, 1e-9));
    expect(subscription.maxLat, closeTo(bounds.north + latHalf / 2, 1e-9));
    expect(subscription.minLon, closeTo(bounds.west - lonHalf / 2, 1e-9));
    expect(subscription.maxLon, closeTo(bounds.east + lonHalf / 2, 1e-9));
    expect(subscription.zoom, 15);
    expect(subscription.lineIds, isNull);
    expect(subscription.focusedPlate, isNull);

    final now = clock.now;
    stream.send(
      snapshot(now, [
        offRoute('LX1', const LatLng(51.5100, -0.1300), now),
        offRoute('LX2', const LatLng(51.5040, -0.1200), now),
        onRoute('LX3', 500, now),
      ]),
    );
    // The badges are ready before the frame that draws them.
    await tester.idle();
    expect(
      busLayer(tester).debugSpriteKeys.map((key) => key.label),
      containsAll(['N73', '73']),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    expect(busLayer(tester).debugDrawnCount, 3);
    expectDrawnAt(tester, 'LX1', const LatLng(51.5100, -0.1300));
    expectDrawnAt(tester, 'LX2', const LatLng(51.5040, -0.1200));
    expectDrawnAt(tester, 'LX3', alongRoute(500));
  });

  testWidgets('a delta moves, adds and removes buses', (tester) async {
    await start(tester);
    final stream = client.live.latest;
    final first = clock.now;
    stream.send(
      snapshot(first, [
        offRoute('LX1', const LatLng(51.5100, -0.1300), first),
        offRoute('LX2', const LatLng(51.5040, -0.1200), first),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugDrawnCount, 2);

    final second = clock.now;
    stream.send(
      delta(
        second,
        vehicles: [
          offRoute('LX1', const LatLng(51.5105, -0.1295), second),
          offRoute('LX4', const LatLng(51.5000, -0.1350), second),
        ],
        removed: ['LX2'],
      ),
    );
    await advance(tester, clock, const Duration(seconds: 4));

    expect(busLayer(tester).debugDrawnCount, 2);
    expect(busLayer(tester).debugPositionOf('LX2'), isNull);
    expectDrawnAt(tester, 'LX1', const LatLng(51.5105, -0.1295));
    expectDrawnAt(tester, 'LX4', const LatLng(51.5000, -0.1350));

    // An empty delta is a heartbeat and changes nothing.
    stream.send(delta(clock.now));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugDrawnCount, 2);
  });

  testWidgets('a bus moves along its route between updates', (tester) async {
    client.network.addRoute('73', liveRoute);
    await start(tester);
    final now = clock.now;
    client.live.latest.send(snapshot(now, [onRoute('LX3', 100, now, v: 10)]));

    await advance(tester, clock, const Duration(seconds: 2));
    expectDrawnAt(tester, 'LX3', alongRoute(120));
    final before = busLayer(tester).debugPositionOf('LX3')!;

    await advance(tester, clock, const Duration(seconds: 4));
    expectDrawnAt(tester, 'LX3', alongRoute(160));
    final after = busLayer(tester).debugPositionOf('LX3')!;
    // North is up the screen.
    expect(after.dy, lessThan(before.dy));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('a small pan inside the loaded area asks for nothing and '
      'keeps the buses and stops; a pan past it asks at once and keeps them '
      'until the answer; zooming well into the next band asks again, but a '
      'pinch wobbling across its edge does not', (tester) async {
    // East of the map's first centre, on screen before and after both pans.
    const busAt = LatLng(51.5090, -0.1218);
    client.network.addStop('east', 'Embankment', lat: 51.5074, lon: -0.1218);
    await start(tester);
    final stream = client.live.latest;
    final controller = mapController(tester);
    expect(client.network.stopsInBoundsRequests, hasLength(1));
    expect(stream.subscriptions, hasLength(1));
    stream.send(snapshot(clock.now, [offRoute('LX1', busAt, clock.now)]));
    await advance(tester, clock, const Duration(seconds: 1));
    expectDrawnAt(tester, 'LX1', busAt);
    expect(find.byKey(StopLayer.keyFor('east')), findsOneWidget);

    // A quarter of a screen east: inside what is loaded.
    controller.move(const LatLng(51.5074, -0.1235), 15);
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.network.stopsInBoundsRequests, hasLength(1));
    expect(stream.subscriptions, hasLength(1));
    expectDrawnAt(tester, 'LX1', busAt);
    expect(find.byKey(StopLayer.keyFor('east')), findsOneWidget);

    // Most of a screen east: past it. Asked at once, not once the map
    // rests, and the bus stays drawn while the snapshot is awaited.
    controller.move(const LatLng(51.5074, -0.1158), 15);
    await tester.pump();
    expect(client.network.stopsInBoundsRequests, hasLength(2));
    expect(stream.subscriptions, hasLength(2));
    expect(client.live.streams, hasLength(1));
    final moved = stream.subscriptions.last;
    final bounds = mapCamera(tester).visibleBounds;
    expect(moved.minLon, lessThan(bounds.west));
    expect(moved.maxLon, greaterThan(bounds.east));
    expect(moved.minLat, lessThan(bounds.south));
    expect(moved.maxLat, greaterThan(bounds.north));
    expect(stream.refused, isFalse);
    await advance(tester, clock, const Duration(milliseconds: 500));
    expectDrawnAt(tester, 'LX1', busAt);
    expect(find.byKey(StopLayer.keyFor('east')), findsOneWidget);

    // Closer within the band, or wobbling just over its edge at 16:
    // nothing. A quarter of a level past the edge: asked again.
    for (final zoom in [15.8, 16.1, 15.9, 16.2]) {
      controller.move(const LatLng(51.5074, -0.1158), zoom);
      await advance(tester, clock, const Duration(milliseconds: 300));
    }
    expect(stream.subscriptions, hasLength(2));
    expect(client.network.stopsInBoundsRequests, hasLength(2));
    controller.move(const LatLng(51.5074, -0.1158), 16.3);
    await tester.pump();
    expect(stream.subscriptions, hasLength(3));
    expect(stream.subscriptions.last.zoom, 16.3);
    expect(client.network.stopsInBoundsRequests, hasLength(3));

    // Back across the edge, not past the slack: nothing.
    controller.move(const LatLng(51.5074, -0.1158), 15.9);
    await advance(tester, clock, const Duration(milliseconds: 300));
    expect(stream.subscriptions, hasLength(3));
    expect(client.network.stopsInBoundsRequests, hasLength(3));
  });

  testWidgets('on Nearby, zoomed out past zoom 13.5 the buses and stops go, '
      'a hint says to zoom in and the stream closes; zooming in opens a new '
      'one, and the stops come back as plain dots until zoom 15', (
    tester,
  ) async {
    client.network.addStop(
      'near',
      'Charing Cross',
      lat: 51.5080,
      lon: -0.1270,
      letter: 'F',
    );
    await start(tester);
    final first = client.live.latest;
    final now = clock.now;
    first.send(
      snapshot(now, [offRoute('LX1', const LatLng(51.5100, -0.1300), now)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(find.byKey(StopLayer.keyFor('near')), findsOneWidget);
    expect(find.text('Zoom in to see live buses'), findsNothing);

    final controller = mapController(tester);
    controller.move(const LatLng(51.5074, -0.1278), 13.4);
    await tester.pump();
    expect(find.text('Zoom in to see live buses'), findsOneWidget);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(busLayer(tester).debugDrawnCount, 0);
    expect(find.byKey(StopLayer.keyFor('near')), findsNothing);
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsNothing);
    expect(first.cancelled, isTrue);
    expect(first.subscriptionsClosed, isTrue);
    await tester.pump(const Duration(minutes: 1));
    expect(client.live.streams, hasLength(1));

    controller.move(const LatLng(51.5074, -0.1278), 13.6);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.text('Zoom in to see live buses'), findsNothing);
    expect(client.live.streams, hasLength(2));
    final second = client.live.latest.subscriptions.single;
    expect(second.zoom, 13.6);
    expect(second.maxLat - second.minLat, lessThanOrEqualTo(serverMaxLatSpan));
    expect(second.maxLon - second.minLon, lessThanOrEqualTo(serverMaxLonSpan));

    client.live.latest.send(
      snapshot(clock.now, [
        offRoute('LX1', const LatLng(51.5100, -0.1300), clock.now),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsOneWidget);
    expect(find.byKey(StopLayer.keyFor('near')), findsNothing);
    expect(stopLetter('F'), findsNothing);

    controller.move(const LatLng(51.5074, -0.1278), 15);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.byKey(StopLayer.keyFor('near')), findsOneWidget);
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsNothing);
    expect(stopLetter('F'), findsOneWidget);
  });

  testWidgets('at zoom 13.5 on a phone, the stops and the stream are asked '
      'for inside the server\'s largest boxes and still cover the view', (
    tester,
  ) async {
    await start(tester);
    mapController(tester).move(const LatLng(51.5074, -0.1278), 13.5);
    await advance(tester, clock, const Duration(milliseconds: 400));

    final view = mapCamera(tester).visibleBounds;
    final stops = client.network.stopsInBoundsRequests.last;
    expect(
      stops.maxLat - stops.minLat,
      lessThanOrEqualTo(serverMaxStopLatSpan),
    );
    expect(
      stops.maxLon - stops.minLon,
      lessThanOrEqualTo(serverMaxStopLonSpan),
    );
    expect(stops.minLat, lessThanOrEqualTo(view.south));
    expect(stops.maxLat, greaterThanOrEqualTo(view.north));
    expect(stops.minLon, lessThanOrEqualTo(view.west));
    expect(stops.maxLon, greaterThanOrEqualTo(view.east));

    final stream = client.live.latest.subscriptions.last;
    expect(stream.maxLat - stream.minLat, lessThanOrEqualTo(serverMaxLatSpan));
    expect(stream.maxLon - stream.minLon, lessThanOrEqualTo(serverMaxLonSpan));
    expect(stream.minLat, lessThanOrEqualTo(view.south));
    expect(stream.maxLat, greaterThanOrEqualTo(view.north));
    expect(stream.minLon, lessThanOrEqualTo(view.west));
    expect(stream.maxLon, greaterThanOrEqualTo(view.east));
  });

  testWidgets('buses moving when Nearby zooms out past zoom 13.5 stop asking '
      'for frames, even when the stream closes a little later', (tester) async {
    client.network.addRoute('73', liveRoute);
    await start(tester);
    final now = clock.now;
    client.live.latest.send(snapshot(now, [onRoute('LX3', 100, now, v: 10)]));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(tester.binding.hasScheduledFrame, isTrue);

    // A pan that loads, then a pinch out straight after: the stream closes
    // once the load's throttle is up, after the buses were hidden.
    final controller = mapController(tester);
    controller.move(const LatLng(51.5074, -0.1100), 15);
    await tester.pump(const Duration(milliseconds: 50));
    controller.move(const LatLng(51.5074, -0.1100), 13);
    await advance(tester, clock, const Duration(seconds: 1));
    expect(client.live.latest.cancelled, isTrue);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('selecting a bus follows it in the next subscription', (
    tester,
  ) async {
    await start(tester);
    final stream = client.live.latest;
    final now = clock.now;
    const at = LatLng(51.5100, -0.1300);
    stream.send(snapshot(now, [offRoute('LX1', at, now)]));
    await advance(tester, clock, const Duration(seconds: 1));

    // A tap waits out the map's double-tap delay.
    const tapped = Duration(milliseconds: 300);
    await tapBus(tester, 'LX1');
    await advance(tester, clock, tapped);
    expect(stream.subscriptions, hasLength(2));
    expect(stream.subscriptions.last.focusedPlate, 'LX1');
    expect(client.live.streams, hasLength(1));

    await tester.tapAt(const Offset(40, 150));
    await advance(tester, clock, tapped);
    expect(stream.subscriptions.last.focusedPlate, isNull);
  });

  testWidgets("once its line's stops have loaded, a bus pauses at the next "
      'stop it reaches, then moves on', (tester) async {
    client.network.addRoute(
      '73',
      liveRoute,
      stops: {
        for (final (id, s) in [('r0', 0.0), ('r1', 300.0), ('r2', 1000.0)])
          id: alongRoute(s),
      },
    );
    await start(tester);
    final now = clock.now;
    client.live.latest.send(snapshot(now, [onRoute('LX3', 200, now, v: 10)]));

    // At 13 m/s (the moving speed past `v`) it is at the stop 300 m along
    // after about 8 s; without the stops it would be 320 m along by 12 s.
    await advance(tester, clock, const Duration(seconds: 12));
    expectDrawnAt(tester, 'LX3', alongRoute(300));
    final standing = busLayer(tester).debugPositionOf('LX3');

    // It stands there for its 15 s dwell.
    await advance(tester, clock, const Duration(seconds: 8));
    expect(busLayer(tester).debugPositionOf('LX3'), standing);

    await advance(tester, clock, const Duration(seconds: 8));
    final moved = busLayer(tester).debugPositionOf('LX3')!;
    // North, up the screen, by tens of metres.
    expect(moved.dy, lessThan(standing!.dy - 10));
    expect(client.network.routeStopsRequests, [
      ('73', RouteDirection.outbound),
    ]);
  });
}
