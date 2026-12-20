import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/views/map/bus_follower.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/focus_network.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _rider = LatLng(51.5320, -0.1060);

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    addFocusNetwork(client.network);
  });

  /// Moves bus LX1 to [to] with a message on the live stream.
  void moveBus(LatLng to) => client.live.latest.send(
    delta(
      clock.now,
      vehicles: [liveBus('LX1', at: to, recordedAt: clock.now)],
    ),
  );

  /// Puts bus LX1 at [start] on the map and focuses it with a tap.
  Future<void> focusBus(WidgetTester tester, LatLng start) async {
    await pumpApp(tester, client: client, clock: clock);
    client.live.latest.send(
      snapshot(clock.now, [liveBus('LX1', at: start, recordedAt: clock.now)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    await tapBus(tester, 'LX1');
    await advance(tester, clock, const Duration(seconds: 1));
    expect(currentFocus(), const BusFocus('LX1'));
  }

  /// How far the bus LX1 was last drawn from the middle of the part of the
  /// map above the sheet at its opening size.
  double offCentre(WidgetTester tester) {
    final drawn = busLayer(tester).debugPositionOf('LX1');
    expect(drawn, isNotNull);
    return (drawn! - clearCentre(tester)).distance;
  }

  testWidgets('the camera keeps the focused bus in the middle of the clear '
      'part of the map, frame by frame as it moves', (tester) async {
    const start = LatLng(51.5100, -0.1300);
    await focusBus(tester, start);
    expect(offCentre(tester), lessThan(1));

    const next = LatLng(51.5120, -0.1300);
    moveBus(next);
    var centre = mapCamera(tester).center;
    for (var i = 0; i < 5; i++) {
      await advance(tester, clock, const Duration(milliseconds: 300));
      expect(offCentre(tester), lessThan(1), reason: 'step $i');
      final moved = mapCamera(tester).center;
      expect(moved.latitude, greaterThan(centre.latitude), reason: 'step $i');
      centre = moved;
    }
    await advance(tester, clock, const Duration(seconds: 2));
    expectInClearCentre(tester, next);
    expect(client.live.latest.subscriptions.last.focusedPlate, 'LX1');
  });

  testWidgets('a pinch zooms without the camera being pulled back to the '
      'bus while the fingers are down, and the bus is centred at the new '
      'zoom after', (tester) async {
    const start = LatLng(51.5100, -0.1300);
    await focusBus(tester, start);
    final startZoom = mapCamera(tester).zoom;

    final size = mapCamera(tester).nonRotatedSize;
    final focal = Offset(size.width * 0.25, size.height * 0.15);
    final left = await tester.startGesture(focal - const Offset(30, 0));
    final right = await tester.startGesture(
      focal + const Offset(30, 0),
      pointer: 2,
    );
    for (var i = 0; i < 10; i++) {
      await left.moveBy(const Offset(-6, 0));
      await right.moveBy(const Offset(6, 0));
      await advance(tester, clock, const Duration(milliseconds: 16));
    }
    expect(mapCamera(tester).zoom, greaterThan(startZoom));
    expect(offCentre(tester), greaterThan(BusFollower.followJump));

    // Fingers held still: nothing moves the camera.
    final pinched = mapCamera(tester).center;
    final zoom = mapCamera(tester).zoom;
    for (var i = 0; i < 30; i++) {
      await advance(tester, clock, const Duration(milliseconds: 16));
      expect(mapCamera(tester).center, pinched, reason: 'frame $i');
      expect(mapCamera(tester).zoom, zoom, reason: 'frame $i');
    }

    await left.up();
    await right.up();
    await advance(tester, clock, const Duration(seconds: 1));
    expect(mapCamera(tester).zoom, zoom);
    expect(offCentre(tester), lessThan(1));
    expect(find.byTooltip('Back to selection'), findsNothing);
  });

  testWidgets('my location stops following the bus, as a pan does, and back '
      'to selection follows it again', (tester) async {
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      location: FakeLocation(position: _rider),
    );
    const start = LatLng(51.5100, -0.1300);
    client.live.latest.send(
      snapshot(clock.now, [liveBus('LX1', at: start, recordedAt: clock.now)]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    focusService().push(const BusFocus('LX1'));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(offCentre(tester), lessThan(1));

    await tester.tap(find.byTooltip('My location'));
    await advance(tester, clock, const Duration(seconds: 1));
    expectInClearCentre(tester, _rider);
    expect(find.byTooltip('Back to selection'), findsOneWidget);

    // The bus moves; the camera stays on the rider.
    const next = LatLng(51.5110, -0.1300);
    moveBus(next);
    await advance(tester, clock, const Duration(seconds: 3));
    expectInClearCentre(tester, _rider);

    await tester.tap(find.byTooltip('Back to selection'));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(offCentre(tester), lessThan(1));
    expect(find.byTooltip('Back to selection'), findsNothing);
  });

  testWidgets('after minutes without GPS, the camera glides to where the bus '
      'turns up 800 m on, and follows it from there', (tester) async {
    // Long enough on one stream to need the server's heartbeats.
    client.live.heartbeat = true;
    const start = LatLng(51.5100, -0.1300);
    await focusBus(tester, start);
    final held = mapCamera(tester).center;

    await advance(tester, clock, const Duration(minutes: 3));
    expect(mapCamera(tester).center, held);

    const jumped = LatLng(51.5172, -0.1300);
    moveBus(jumped);
    await advance(tester, clock, const Duration(milliseconds: 100));
    expect(offCentre(tester), lessThan(1));
    await advance(tester, clock, const Duration(seconds: 2));
    expect(offCentre(tester), lessThan(1));
    expectInClearCentre(tester, jumped);
    expect(
      client.live.latest.subscriptions.last.maxLat,
      greaterThan(jumped.latitude),
    );
  });

  testWidgets('a pan stops following the bus, and back to selection follows '
      'it again', (tester) async {
    await focusBus(tester, const LatLng(51.5100, -0.1278));
    expect(find.byTooltip('Back to selection'), findsNothing);

    // Followed out of view.
    const away = LatLng(51.5300, -0.0900);
    moveBus(away);
    await advance(tester, clock, const Duration(milliseconds: 1500));
    expectInClearCentre(tester, away);

    // The rider pans: no more following.
    await tester.dragFrom(const Offset(200, 150), const Offset(-150, 60));
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to selection'), findsOneWidget);
    const further = LatLng(51.5400, -0.0700);
    moveBus(further);
    await advance(tester, clock, const Duration(milliseconds: 400));
    final drifted = screenOf(tester, further);
    expect((drifted - clearCentre(tester)).distance, greaterThan(50));

    await tester.tap(find.byTooltip('Back to selection'));
    await advance(tester, clock, const Duration(milliseconds: 1500));
    expectInClearCentre(tester, further);
    expect(find.byTooltip('Back to selection'), findsNothing);

    // Following again.
    const onward = LatLng(51.5600, -0.0400);
    moveBus(onward);
    await advance(tester, clock, const Duration(milliseconds: 1500));
    expectInClearCentre(tester, onward);
  });

  testWidgets('back to selection shows once the stop is panned away, and '
      'brings it back', (tester) async {
    await pumpApp(tester, client: client, clock: clock);
    await tester.tap(find.byKey(StopLayer.keyFor(focusStop)));
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(find.byTooltip('Back to selection'), findsNothing);

    mapController(tester).move(const LatLng(51.5300, -0.0900), 15);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to selection'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to selection'));
    await advance(tester, clock, const Duration(milliseconds: 500));
    expectInClearCentre(tester, focusStopAt);
    expect(mapCamera(tester).zoom, greaterThanOrEqualTo(16));
    expect(find.byTooltip('Back to selection'), findsNothing);

    // The sheet's title does the same.
    mapController(tester).move(const LatLng(51.4900, -0.1600), 14);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to selection'), findsOneWidget);
    await tester.tap(find.text('Charing Cross').last);
    await advance(tester, clock, const Duration(milliseconds: 500));
    expectInClearCentre(tester, focusStopAt);
    expect(find.byTooltip('Back to selection'), findsNothing);
  });

  testWidgets('back to selection fits the route again after a pan away', (
    tester,
  ) async {
    await pumpApp(tester, client: client, clock: clock);
    focusService().push(const RouteFocus('73', RouteDirection.outbound));
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(find.byTooltip('Back to selection'), findsNothing);

    mapController(tester).move(const LatLng(51.4500, -0.3000), 15);
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(find.byTooltip('Back to selection'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to selection'));
    await advance(tester, clock, const Duration(milliseconds: 500));
    final camera = mapCamera(tester);
    for (final point in [focusRouteStart, focusRouteEnd]) {
      final at = camera.latLngToScreenOffset(point);
      expect(at.dx, inInclusiveRange(0, camera.nonRotatedSize.width));
      expect(at.dy, inInclusiveRange(0, clearHeight(tester)));
    }
    expect(find.byTooltip('Back to selection'), findsNothing);
  });

  group('the my-location button', () {
    testWidgets('goes back to the rider at zoom 16, and is filled while the '
        'map is on them', (tester) async {
      await pumpApp(
        tester,
        client: client,
        clock: clock,
        location: FakeLocation(position: _rider),
      );
      await advance(tester, clock, const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.my_location), findsOneWidget);

      mapController(tester).move(const LatLng(51.5000, -0.1500), 14);
      await advance(tester, clock, const Duration(milliseconds: 400));
      expect(find.byIcon(Icons.my_location), findsNothing);
      expect(find.byIcon(Icons.location_searching), findsOneWidget);

      await tester.tap(find.byTooltip('My location'));
      await advance(tester, clock, const Duration(milliseconds: 500));
      expect(mapCamera(tester).zoom, 16);
      expectInClearCentre(tester, _rider);
      expect(find.byIcon(Icons.my_location), findsOneWidget);
    });

    testWidgets('without permission asks for it, then goes to the rider', (
      tester,
    ) async {
      final location = FakeLocation(
        access: LocationAccess.denied,
        onRequest: LocationAccess.granted,
        position: _rider,
      );
      await pumpApp(
        tester,
        client: client,
        clock: clock,
        location: location,
        preferences: {LocationService.askedKey: true},
      );
      expect(mapCamera(tester).center, isNot(_rider));

      await tester.tap(find.byTooltip('My location'));
      await advance(tester, clock, const Duration(milliseconds: 600));
      expect(location.requests, 1);
      expectInClearCentre(tester, _rider);
    });

    testWidgets('with location off for good offers the phone\'s settings', (
      tester,
    ) async {
      final location = FakeLocation(access: LocationAccess.deniedForever);
      await pumpApp(tester, client: client, location: location);

      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SnackBarAction, 'Open settings'));
      await tester.pumpAndSettle();
      expect(location.settingsOpened, 1);
      expect(location.requests, 0);
    });
  });
}
