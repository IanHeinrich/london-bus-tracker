import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/views/map/map_view.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/selected_stop_layer.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:bustracker_flutter/ui/common/busy_notice.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/focus_network.dart';
import '../../helpers/frames.dart';
import '../../helpers/lifecycle.dart';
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

  testWidgets('stops show on the map as squares from zoom 15; tapping one '
      'opens it, drawn selected, and back returns to Nearby', (tester) async {
    client.network.addStop(
      'near',
      'Angel Station',
      lat: north(_rider, 100).latitude,
      lon: _rider.longitude,
      letter: 'F',
    );
    await pumpApp(
      tester,
      client: client,
      location: FakeLocation(position: _rider),
    );
    expect(mapCamera(tester).zoom, greaterThanOrEqualTo(StopLayer.squareZoom));
    expect(find.byKey(StopLayer.keyFor('near')), findsOneWidget);

    await tester.tap(find.byKey(StopLayer.keyFor('near')));
    await tester.pumpAndSettle();
    expect(currentFocus(), const StopFocus('near'));
    expect(
      tester
          .widget<SelectedStopLayer>(find.byType(SelectedStopLayer))
          .stop
          ?.naptanId,
      'near',
    );
    expect(find.byType(NearbySheet), findsNothing);

    await pressBack(tester);
    expect(currentFocus(), const NearbyFocus());
    expect(find.byType(MapView), findsOneWidget);
    expect(find.byType(NearbySheet), findsOneWidget);
    expect(
      tester.widget<SelectedStopLayer>(find.byType(SelectedStopLayer)).stop,
      isNull,
    );

    // Zoomed out a little, they are plain dots; further, they go.
    final controller = mapController(tester);
    controller.move(_rider, 14);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(StopLayer.keyFor('near')), findsNothing);
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsOneWidget);
    expect(stopLetter('F'), findsNothing);

    await tester.tap(find.byKey(StopLayer.plainKeyFor('near')));
    await tester.pumpAndSettle();
    expect(currentFocus(), const StopFocus('near'));
    await pressBack(tester);

    controller.move(_rider, 13.4);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsNothing);
  });

  testWidgets('the X on any focus sheet closes every focus back to Nearby, '
      'while back goes one level', (tester) async {
    await pumpApp(tester, client: client);
    final focus = focusService();
    const route = RouteFocus('73', RouteDirection.outbound);
    const stop = StopFocus('a');
    const bus = BusFocus('LX1', fromStop: 'a');

    focus
      ..push(route)
      ..push(stop)
      ..push(bus);
    await tester.pumpAndSettle();
    await pressBack(tester);
    expect(focus.current, stop);
    expect(focus.stack, hasLength(3));

    for (final top in const <MapFocus>[bus, stop, route]) {
      focus.reset();
      for (final mode in const <MapFocus>[route, stop, bus]) {
        focus.push(mode);
        if (mode == top) break;
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(focus.current, const NearbyFocus(), reason: '$top');
      expect(focus.stack, hasLength(1), reason: '$top');
      expect(find.byType(NearbySheet), findsOneWidget, reason: '$top');
    }
  });

  testWidgets('stops that fail to load are tried again, and show', (
    tester,
  ) async {
    client.network.error = const ServerpodClientNetworkException('offline');
    await pumpApp(tester, client: client, clock: clock);
    expect(find.byKey(StopLayer.keyFor(focusStop)), findsNothing);

    client.network.error = null;
    await advance(tester, clock, const Duration(seconds: 1));
    expect(find.byKey(StopLayer.keyFor(focusStop)), findsNothing);
    await advance(tester, clock, const Duration(seconds: 5));
    expect(find.byKey(StopLayer.keyFor(focusStop)), findsOneWidget);
  });

  testWidgets('stops show after the camera moves to the rider\'s first fix', (
    tester,
  ) async {
    const rider = LatLng(51.4980, -0.2100);
    client.network.addStop(
      'olympia',
      'Kensington Olympia',
      lat: north(rider, 110).latitude,
      lon: rider.longitude,
    );
    final location = FakeLocation();
    await pumpApp(tester, client: client, clock: clock, location: location);
    expect(find.byKey(StopLayer.keyFor('olympia')), findsNothing);

    location.moveTo(rider);
    await advance(tester, clock, const Duration(milliseconds: 500));

    expect(mapCamera(tester).zoom, 16);
    expect(find.byKey(StopLayer.keyFor('olympia')), findsOneWidget);
  });

  group('at a stop', () {
    testWidgets('a focused stop that fails to load is tried again, and '
        'shows', (tester) async {
      await pumpApp(tester, client: client, clock: clock);
      client.network.error = const ServerpodClientNetworkException('offline');
      focusService().push(const StopFocus(focusStop));
      mapController(tester).move(const LatLng(51.5300, -0.0900), 12);
      await advance(tester, clock, const Duration(milliseconds: 500));
      expect(find.byKey(StopLayer.keyFor(focusStop)), findsNothing);

      client.network.error = null;
      await advance(tester, clock, const Duration(seconds: 1));
      expect(find.byKey(StopLayer.keyFor(focusStop)), findsNothing);
      await advance(tester, clock, const Duration(seconds: 5));
      expect(find.byKey(StopLayer.keyFor(focusStop)), findsOneWidget);
      expectInClearCentre(tester, focusStopAt);
    });

    testWidgets('the stop is drawn in the accent, unlike the stops around '
        'it, at any zoom', (tester) async {
      await pumpApp(tester, client: client, clock: clock);
      Color? fill() =>
          (tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byKey(StopLayer.keyFor(focusStop)),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration?)
              ?.color;
      final palette = Theme.of(
        tester.element(find.byType(BusLayer)),
      ).extension<AppPalette>()!;
      expect(fill(), palette.card);

      await tester.tap(find.byKey(StopLayer.keyFor(focusStop)));
      await advance(tester, clock, const Duration(milliseconds: 500));
      expect(fill(), palette.busMarkers.accent);
      expect(fill(), isNot(palette.card));

      for (final zoom in [12.0, 17.0]) {
        mapController(tester).move(focusStopAt, zoom);
        await advance(tester, clock, const Duration(milliseconds: 400));
        expect(
          find.byKey(StopLayer.keyFor(focusStop)),
          findsOneWidget,
          reason: 'zoom $zoom',
        );
      }
    });

    testWidgets('the stream asks for the stop\'s lines; only their buses are '
        'drawn, and the chips narrow them', (tester) async {
      await pumpApp(tester, client: client, clock: clock);
      final now = clock.now;
      client.arrivals.stops[focusStop] = [
        arrival(
          'B73',
          now,
          due: const Duration(minutes: 3),
          lineId: '73',
          destination: 'Somewhere',
        ),
        arrival(
          'B38',
          now,
          due: const Duration(minutes: 7),
          lineId: '38',
          destination: 'Somewhere',
        ),
      ];
      await tester.tap(find.byKey(StopLayer.keyFor(focusStop)));
      await advance(tester, clock, const Duration(milliseconds: 500));
      client.live.latest.send(
        snapshot(clock.now, [
          liveBus(
            'B73',
            lineId: '73',
            at: const LatLng(51.5085, -0.1265),
            recordedAt: clock.now,
          ),
          liveBus(
            'B38',
            lineId: '38',
            at: const LatLng(51.5075, -0.1285),
            recordedAt: clock.now,
          ),
          liveBus(
            'B30',
            lineId: '30',
            at: const LatLng(51.5078, -0.1260),
            recordedAt: clock.now,
          ),
        ]),
      );
      await advance(tester, clock, const Duration(seconds: 1));

      expect(client.live.latest.subscriptions.last.lineIds, ['38', '73']);
      expect(busLayer(tester).debugPositionOf('B73'), isNotNull);
      expect(busLayer(tester).debugPositionOf('B38'), isNotNull);
      expect(busLayer(tester).debugPositionOf('B30'), isNull);

      await tester.tap(find.byKey(const ValueKey('line-filter:73')));
      await advance(tester, clock, const Duration(milliseconds: 200));
      expect(busLayer(tester).debugPositionOf('B73'), isNotNull);
      expect(busLayer(tester).debugPositionOf('B38'), isNull);
    });
  });

  group('on a route', () {
    Future<void> openRoute(WidgetTester tester) async {
      await pumpApp(tester, client: client, clock: clock);
      focusService().push(const RouteFocus('73', RouteDirection.outbound));
      await advance(tester, clock, const Duration(milliseconds: 500));
    }

    testWidgets('the stream asks for the line; zoomed out, only its buses '
        'are drawn, with its line both ways and its stops as dots', (
      tester,
    ) async {
      await openRoute(tester);
      expect(client.live.latest.subscriptions.last.lineIds, ['73']);
      expect(routePolylines(tester), hasLength(2));
      expect(find.byKey(StopLayer.dotKeyFor('r2')), findsOneWidget);

      mapController(tester).move(const LatLng(51.5100, -0.1200), 10);
      await advance(tester, clock, const Duration(milliseconds: 400));
      final wide = client.live.latest.subscriptions.last;
      expect(wide.lineIds, ['73']);
      expect(wide.maxLon - wide.minLon, greaterThan(serverMaxLonSpan));
      expect(client.live.latest.refused, isFalse);

      final now = clock.now;
      client.live.latest.send(
        snapshot(now, [
          liveBus(
            'FAR',
            lineId: '73',
            at: const LatLng(51.5600, -0.0500),
            recordedAt: now,
          ),
          liveBus(
            'NEAR',
            lineId: '73',
            at: const LatLng(51.5100, -0.1300),
            recordedAt: now,
          ),
          liveBus(
            'OTHER',
            lineId: '30',
            at: const LatLng(51.5100, -0.1250),
            recordedAt: now,
          ),
        ]),
      );
      await advance(tester, clock, const Duration(seconds: 1));
      expect(busLayer(tester).debugPositionOf('FAR'), isNotNull);
      expect(busLayer(tester).debugPositionOf('NEAR'), isNotNull);
      expect(busLayer(tester).debugPositionOf('OTHER'), isNull);
      expect(find.byKey(StopLayer.dotKeyFor('r2')), findsOneWidget);
    });

    testWidgets('a bus drawn over a stop\'s dot wins the tap; a bare dot '
        'opens its stop', (tester) async {
      await openRoute(tester);
      final now = clock.now;
      client.live.latest.send(
        snapshot(now, [
          liveBus(
            'LX1',
            lineId: '73',
            at: const LatLng(51.5164, -0.1278),
            recordedAt: now,
          ),
        ]),
      );
      await advance(tester, clock, const Duration(seconds: 1));
      expect(busLayer(tester).debugPositionOf('LX1'), isNotNull);

      await tester.tap(find.byKey(StopLayer.dotKeyFor('r2')));
      await advance(tester, clock, const Duration(milliseconds: 400));
      expect(currentFocus(), const BusFocus('LX1'));

      focusService().pop();
      await advance(tester, clock, const Duration(milliseconds: 500));
      expect(
        currentFocus(),
        const RouteFocus('73', RouteDirection.outbound),
      );
      await tester.tap(find.byKey(StopLayer.dotKeyFor('r3')));
      await advance(tester, clock, const Duration(milliseconds: 400));
      expect(currentFocus(), const StopFocus('r3'));
    });

    testWidgets('a route whose stops fail to load has them asked for again, '
        'and shows them as dots', (tester) async {
      client.network.routeStopsError = Exception('down');
      await openRoute(tester);
      expect(find.byKey(StopLayer.dotKeyFor('r2')), findsNothing);

      client.network.routeStopsError = null;
      await advance(tester, clock, const Duration(seconds: 1));
      expect(find.byKey(StopLayer.dotKeyFor('r2')), findsNothing);
      await advance(tester, clock, const Duration(seconds: 5));
      expect(find.byKey(StopLayer.dotKeyFor('r2')), findsOneWidget);
    });

    testWidgets('a retry for a route\'s stops the server turns away as busy '
        'does not show the busy notice again', (tester) async {
      client.network.routeStopsError = RateLimitedException(
        message: 'Slow down',
        retryAfterSeconds: 10,
      );
      await openRoute(tester);
      expect(find.text(BusyNotice.text), findsOneWidget);
      await advance(tester, clock, const Duration(seconds: 8));
      expect(find.text(BusyNotice.text), findsNothing);

      final asked = client.network.routeStopsRequests.length;
      for (var i = 0; i < 10; i++) {
        await advance(tester, clock, const Duration(seconds: 1));
        expect(find.text(BusyNotice.text), findsNothing);
      }
      expect(client.network.routeStopsRequests.length, greaterThan(asked));
    });

    testWidgets('a route whose shape fails to load is asked for again, and '
        'drawn and framed, with nothing else changing', (tester) async {
      client.live.heartbeat = true;
      client.network.shapeError = Exception('down');
      await openRoute(tester);
      expect(routePolylines(tester), isEmpty);

      client.network.shapeError = null;
      await advance(tester, clock, const Duration(seconds: 1));
      expect(routePolylines(tester), isEmpty);
      await advance(tester, clock, RouteShapeService.firstRetryDelay);
      expect(routePolylines(tester), hasLength(2));
      final clear = Offset.zero & Size(400, clearHeight(tester));
      for (final end in [focusRouteStart, focusRouteEnd]) {
        expect(clear.contains(screenOf(tester, end)), isTrue, reason: '$end');
      }
    });
  });

  testWidgets('on a bus, only its line\'s buses and its line are drawn, and '
      'the stream asks for the line and the bus', (tester) async {
    await pumpApp(tester, client: client, clock: clock);
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        liveBus(
          'LX1',
          lineId: '73',
          at: const LatLng(51.5100, -0.1278),
          recordedAt: now,
        ),
        liveBus(
          'LX2',
          lineId: '73',
          at: const LatLng(51.5050, -0.1300),
          recordedAt: now,
        ),
        liveBus(
          'LX3',
          lineId: '30',
          at: const LatLng(51.5090, -0.1250),
          recordedAt: now,
        ),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    await tapBus(tester, 'LX1');
    await advance(tester, clock, const Duration(milliseconds: 400));
    expect(currentFocus(), const BusFocus('LX1'));
    final subscription = client.live.latest.subscriptions.last;
    expect(subscription.lineIds, ['73']);
    expect(subscription.focusedPlate, 'LX1');
    expect(busLayer(tester).debugPositionOf('LX2'), isNotNull);
    expect(busLayer(tester).debugPositionOf('LX3'), isNull);
    expect(routePolylines(tester), hasLength(1));
    expect(find.byKey(StopLayer.dotKeyFor('r2')), findsOneWidget);
  });
}
