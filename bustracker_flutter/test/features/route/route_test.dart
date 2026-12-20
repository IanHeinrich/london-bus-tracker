import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/route_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/route_sheet_model.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/widgets.dart' show Key, Offset, Size;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

BusStop _stop(String id, String name, double lat) =>
    busStop(id, LatLng(lat, -0.1100), name: name);

/// Four stops running south, a kilometre and a half end to end.
final _stops = [
  _stop('a', 'Stoke Newington', 51.5600),
  _stop('b', 'Newington Green', 51.5560),
  _stop('c', 'Angel Station', 51.5520),
  _stop('d', 'Oxford Circus', 51.5470),
];

LiveVehicle _bus(
  String plate,
  RouteDirection direction,
  double s, {
  String lineId = '73',
  LatLng at = const LatLng(51.5074, -0.1278),
  DateTime? recordedAt,
}) => liveBus(
  plate,
  at: at,
  recordedAt: recordedAt ?? DateTime.utc(2026, 12, 6, 12),
  lineId: lineId,
  direction: direction,
  s: s,
);

RouteShape _shape(RouteDirection direction, List<BusStop> stops) => routeShape(
  '73',
  [for (final stop in stops) LatLng(stop.lat, stop.lon)],
  direction: direction,
  version: 'v-${direction.name}',
  stopNaptanIds: [for (final stop in stops) stop.naptanId],
);

double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    final network = client.network..addLine('73');
    network.routeStopLists[('73', RouteDirection.outbound)] = RouteStops(
      lineId: '73',
      direction: RouteDirection.outbound,
      version: 'v-outbound',
      stops: _stops,
      stopS: [0, 400, 900, 1500],
      terminusName: 'Oxford Circus',
    );
    network.routeStopLists[('73', RouteDirection.inbound)] = RouteStops(
      lineId: '73',
      direction: RouteDirection.inbound,
      version: 'v-inbound',
      stops: _stops.reversed.toList(),
      stopS: [0, 600, 1100, 1500],
      terminusName: 'Stoke Newington',
    );
    network.shapes[('73', RouteDirection.outbound)] = _shape(
      RouteDirection.outbound,
      _stops,
    );
    network.shapes[('73', RouteDirection.inbound)] = _shape(
      RouteDirection.inbound,
      _stops.reversed.toList(),
    );
    client.live.lines['73'] = [
      _bus('OUT1', RouteDirection.outbound, 600),
      _bus('OUT2', RouteDirection.outbound, 1200),
      _bus('IN1', RouteDirection.inbound, 100),
    ];
  });

  Future<void> openRoute(WidgetTester tester) async {
    await pumpApp(tester, client: client, clock: clock);
    await openSheet(tester, const RouteFocus('73', RouteDirection.outbound));
  }

  testWidgets('a route lists its stops in calling order with its buses '
      'between the stops they have passed, and the toggle switches to the '
      'other direction in place', (tester) async {
    await openRoute(tester);

    expect(find.byType(RouteSheet), findsOneWidget);
    expect(find.text('To Oxford Circus'), findsOneWidget);
    expect(find.text('To Stoke Newington'), findsOneWidget);
    expect(find.text('2 buses running'), findsOneWidget);

    final order = [
      SpacingStrip.stopKey('a'),
      SpacingStrip.stopKey('b'),
      SpacingStrip.busKey('OUT1'),
      SpacingStrip.stopKey('c'),
      SpacingStrip.busKey('OUT2'),
      SpacingStrip.stopKey('d'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(_top(tester, order[i - 1]), lessThan(_top(tester, order[i])));
    }
    expect(find.byKey(SpacingStrip.busKey('IN1')), findsNothing);

    await tester.tap(find.text('To Stoke Newington'));
    await tester.pump();
    await tester.pump();
    expect(currentFocus(), const RouteFocus('73', RouteDirection.inbound));
    expect(focusService().stack, hasLength(2));

    await tester.drag(find.text('Route 73'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('1 bus running'), findsOneWidget);
    expect(
      _top(tester, SpacingStrip.stopKey('d')),
      lessThan(_top(tester, SpacingStrip.busKey('IN1'))),
    );
    expect(
      _top(tester, SpacingStrip.busKey('IN1')),
      lessThan(_top(tester, SpacingStrip.stopKey('c'))),
    );
    expect(
      _top(tester, SpacingStrip.stopKey('c')),
      lessThan(_top(tester, SpacingStrip.stopKey('a'))),
    );
    expect(find.byKey(SpacingStrip.busKey('OUT1')), findsNothing);
  });

  testWidgets('the line\'s buses are asked for again about every 15 s', (
    tester,
  ) async {
    await openRoute(tester);
    expect(client.live.lineRequests, ['73']);

    client.live.lines['73'] = [_bus('OUT1', RouteDirection.outbound, 1000)];
    await advance(tester, clock, const Duration(seconds: 15), step: second);
    expect(client.live.lineRequests, ['73', '73']);
    expect(find.text('1 bus running'), findsOneWidget);
    expect(find.byKey(SpacingStrip.busKey('OUT2')), findsNothing);
  });

  testWidgets('a fix for the line on the live stream moves its bus along the '
      'list and adds a bus the poll has not seen, before the next poll', (
    tester,
  ) async {
    await openRoute(tester);
    expect(find.text('2 buses running'), findsOneWidget);
    expect(client.live.lineRequests, ['73']);

    final later = DateTime.utc(2026, 12, 6, 12, 0, 5);
    client.live.latest.send(
      delta(
        later,
        vehicles: [
          _bus('OUT1', RouteDirection.outbound, 1000, recordedAt: later),
          _bus('OUT3', RouteDirection.outbound, 100, recordedAt: later),
          _bus('ELSE', RouteDirection.outbound, 100, lineId: '38'),
        ],
      ),
    );
    // The fake stream delivers after the first frame's build; the second
    // shows it.
    await tester.pump();
    await tester.pump();

    expect(client.live.lineRequests, ['73']);
    expect(find.text('3 buses running'), findsOneWidget);
    expect(find.byKey(SpacingStrip.busKey('ELSE')), findsNothing);
    final order = [
      SpacingStrip.stopKey('a'),
      SpacingStrip.busKey('OUT3'),
      SpacingStrip.stopKey('b'),
      SpacingStrip.stopKey('c'),
      SpacingStrip.busKey('OUT1'),
      SpacingStrip.busKey('OUT2'),
      SpacingStrip.stopKey('d'),
    ];
    for (var i = 1; i < order.length; i++) {
      expect(_top(tester, order[i - 1]), lessThan(_top(tester, order[i])));
    }
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('opening a route fits the map to its line above the sheet', (
    tester,
  ) async {
    await openRoute(tester);

    final camera = mapCamera(tester);
    final size = camera.nonRotatedSize;
    final clear = clearHeight(tester);
    for (final stop in _stops) {
      final at = camera.latLngToScreenOffset(LatLng(stop.lat, stop.lon));
      expect(at.dx, inInclusiveRange(0, size.width), reason: stop.name);
      expect(at.dy, inInclusiveRange(0, clear), reason: stop.name);
    }
    // Fitted, not just moved: the line spans most of the clear part.
    final top = camera.latLngToScreenOffset(
      LatLng(_stops.first.lat, _stops.first.lon),
    );
    final bottom = camera.latLngToScreenOffset(
      LatLng(_stops.last.lat, _stops.last.lon),
    );
    expect(bottom.dy - top.dy, greaterThan(clear / 2));
  });

  testWidgets('on a wide window, opening a route fits the map to its line '
      'right of the side panel', (tester) async {
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      size: const Size(1400, 900),
    );
    focusService().push(const RouteFocus('73', RouteDirection.outbound));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    final camera = mapCamera(tester);
    final size = camera.nonRotatedSize;
    for (final stop in _stops) {
      final at = camera.latLngToScreenOffset(LatLng(stop.lat, stop.lon));
      expect(
        at.dx,
        inInclusiveRange(SidePanelSize.forWindow(size).cover, size.width),
        reason: stop.name,
      );
      expect(at.dy, inInclusiveRange(0, size.height), reason: stop.name);
    }
    final top = camera.latLngToScreenOffset(
      LatLng(_stops.first.lat, _stops.first.lon),
    );
    final bottom = camera.latLngToScreenOffset(
      LatLng(_stops.last.lat, _stops.last.lon),
    );
    expect(bottom.dy - top.dy, greaterThan(size.height / 2));
  });

  testWidgets('the map draws the chosen direction solid and the other '
      'faint, its buses filled or outlined and other lines not drawn', (
    tester,
  ) async {
    await openRoute(tester);
    PolylineLayer drawn() => tester.widget<PolylineLayer>(
      find.descendant(
        of: find.byType(RouteLineLayer),
        matching: find.byType(PolylineLayer),
      ),
    );
    final before = drawn();
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        _bus('OUT1', RouteDirection.outbound, 600, recordedAt: now),
        _bus(
          'IN1',
          RouteDirection.inbound,
          100,
          at: const LatLng(51.5060, -0.1290),
          recordedAt: now,
        ),
        _bus(
          'OTHER',
          RouteDirection.outbound,
          50,
          lineId: '30',
          at: const LatLng(51.5090, -0.1250),
          recordedAt: now,
        ),
      ]),
    );
    await tester.pump();
    await tester.pump();

    // The map rebuilt for the buses; the line layer is the same widget,
    // so flutter_map keeps its projected lines.
    expect(identical(drawn(), before), isTrue);

    expect(busVariants(tester), {
      'OUT1': BusVariant.route,
      'IN1': BusVariant.routeAlt,
    });

    List<Polyline> lines() => routePolylines(tester);

    // Outlined other way first, then the chosen way solid over it.
    expect(lines(), hasLength(2));
    expect(lines().last.points.first, LatLng(_stops.first.lat, -0.11));
    expect(lines().last.strokeWidth, greaterThan(lines().first.strokeWidth));

    await tester.tap(find.text('To Stoke Newington'));
    await tester.pump();
    await tester.pump();

    expect(busVariants(tester), {
      'OUT1': BusVariant.routeAlt,
      'IN1': BusVariant.route,
    });
    expect(lines().last.points.first, LatLng(_stops.last.lat, -0.11));
  });

  testWidgets('tapping a stop in the list opens it, as its dot on the map '
      'does, gliding in to it above the sheet at zoom 16; back returns to '
      'the route, fitted again', (tester) async {
    client.network.addStop('c', 'Angel Station', lat: 51.5520, lon: -0.1100);
    await openRoute(tester);
    MapCamera camera() => mapCamera(tester);
    final fitZoom = camera().zoom;
    expect(fitZoom, lessThan(16));

    await tester.tap(find.byKey(SpacingStrip.stopKey('c')));
    await tester.pumpAndSettle();
    expect(currentFocus(), const StopFocus('c'));
    expect(focusService().stack, hasLength(3));
    expect(camera().zoom, 16);
    expectInClearCentre(tester, const LatLng(51.5520, -0.1100));

    await pressBack(tester);
    expect(currentFocus(), const RouteFocus('73', RouteDirection.outbound));
    expect(find.byType(RouteSheet), findsOneWidget);
    expect(camera().zoom, closeTo(fitZoom, 1e-9));
    for (final stop in _stops) {
      final at = camera().latLngToScreenOffset(LatLng(stop.lat, stop.lon));
      expect(
        at.dx,
        inInclusiveRange(0, camera().nonRotatedSize.width),
        reason: stop.name,
      );
      expect(
        at.dy,
        inInclusiveRange(0, clearHeight(tester)),
        reason: stop.name,
      );
    }
  });

  testWidgets('a route whose stops cannot be had says so, and lists them '
      'once they load', (tester) async {
    const unavailable = 'This route’s stops aren’t available.';
    client.network.routeStopsError = Exception('down');
    await openRoute(tester);
    expect(find.text(unavailable), findsOneWidget);

    client.network.routeStopsError = null;
    await tester.pump(RouteSheetModel.stopsRetryDelay);
    await tester.pumpAndSettle();
    expect(find.text(unavailable), findsNothing);
    expect(find.byKey(SpacingStrip.stopKey('a')), findsOneWidget);
  });
}
