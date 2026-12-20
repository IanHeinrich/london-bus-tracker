import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/map_hover/map_hover_card.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_hover_ring.dart';
import 'package:bustracker_flutter/features/route/widgets/hover_line_layer/hover_line_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:bustracker_flutter/ui/common/countdown_eta.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// A desktop browser window.
const _desktop = Size(1400, 900);

const _angel = '490000007F';

/// Angel Station, east of the map's first centre: right of the panel.
const _stopAt = LatLng(51.5074, -0.1200);

/// Where the test bus is: a little north of the stop.
const _busAt = LatLng(51.5090, -0.1200);

/// The line glowing under a hovered bus, if any.
RouteLineSpec? _glowing(WidgetTester tester) =>
    tester.state<HoverLineLayerState>(find.byType(HoverLineLayer)).debugGlowing;

/// [finder] inside the map's hover card.
Finder _inCard(Finder finder) =>
    find.descendant(of: find.byType(MapHoverCard), matching: finder);

/// A mouse, resting at the window's top right corner until moved.
Future<TestGesture> _mouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(1390, 10));
  addTearDown(mouse.removePointer);
  return mouse;
}

/// The arrivals endpoint of a server that never answers a stop's
/// arrivals.
class _SilentArrivals extends FakeArrivalsEndpoint {
  _SilentArrivals(super.caller);

  @override
  Future<StopArrivals> atStop(String naptanId) {
    stopRequests.add(naptanId);
    return Completer<StopArrivals>().future;
  }
}

class _SilentClient extends FakeClient {
  late final _silent = _SilentArrivals(this);

  @override
  FakeArrivalsEndpoint get arrivals => _silent;
}

void main() {
  late FakeClient client;
  late FakeClock clock;

  void catalogue(FakeClient client) {
    client.network
      ..addStop(
        _angel,
        'Angel Station',
        lat: _stopAt.latitude,
        lon: _stopAt.longitude,
        letter: 'F',
        lines: ['38', '73'],
      )
      ..addLine('38')
      ..addLine('73');
  }

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    catalogue(client);
  });

  /// Puts bus [plate], going to Oxford Circus, alone on the live map at
  /// [at], its fix taken now unless [recordedAt] says when.
  void sendBus(String plate, LatLng at, {DateTime? recordedAt}) =>
      client.live.latest.send(
        snapshot(clock.now, [
          liveBus(
            plate,
            at: at,
            recordedAt: recordedAt ?? clock.now,
            destination: 'Oxford Circus',
          ),
        ]),
      );

  testWidgets('hovering a stop\'s arrival row rings its bus on the map and '
      'glows under its line, and leaving the row clears both', (tester) async {
    client.network.addRoute('73', const [
      LatLng(51.5000, -0.1200),
      LatLng(51.5200, -0.1200),
    ]);
    final now = clock.now;
    client.arrivals.stops[_angel] = [
      arrival(
        'LTZ1',
        now,
        due: const Duration(minutes: 2),
        vehicle: liveBus(
          'LTZ1',
          at: _busAt,
          recordedAt: now,
          destination: 'Oxford Circus',
        ),
      ),
    ];
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    focusService().push(const StopFocus(_angel));
    await advance(tester, clock, const Duration(seconds: 1));
    sendBus('LTZ1', _busAt, recordedAt: now);
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busLayer(tester).debugPositionOf('LTZ1'), isNotNull);
    expect(busLayer(tester).debugHovered, isNull);

    final mouse = await _mouse(tester);
    final row = find.byKey(
      ArrivalRow.keyFor(client.arrivals.stops[_angel]!.single),
    );
    await mouse.moveTo(tester.getCenter(row));
    await advance(tester, clock, const Duration(milliseconds: 100));

    expect(busLayer(tester).debugHovered, 'LTZ1');
    expect(_glowing(tester)?.lineId, '73');
    // A list row's highlight brings no card over the map.
    expect(_inCard(find.byType(LineBadge)), findsNothing);

    await mouse.moveTo(tester.getTopLeft(row) - const Offset(0, 40));
    await advance(tester, clock, const Duration(milliseconds: 100));

    expect(busLayer(tester).debugHovered, isNull);
    expect(_glowing(tester), isNull);
  });

  testWidgets('hovering a bus on the map shows a card with its line, where '
      'it is going and its GPS age; moving off it hides the card', (
    tester,
  ) async {
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    final recorded = clock.now;
    await advance(tester, clock, const Duration(seconds: 12));
    sendBus('LX1', _busAt, recordedAt: recorded);
    await advance(tester, clock, const Duration(seconds: 1));
    final bus = busLayer(tester).debugPositionOf('LX1');
    expect(bus, isNotNull);

    final mouse = await _mouse(tester);
    await mouse.moveTo(bus!);
    // Looked at once the frame is painted, then drawn in the next.
    await advance(tester, clock, const Duration(milliseconds: 200));

    expect(_inCard(find.text('to Oxford Circus')), findsOneWidget);
    expect(
      _inCard(
        find.descendant(of: find.byType(LineBadge), matching: find.text('73')),
      ),
      findsOneWidget,
    );
    expect(_inCard(find.text('GPS 13 s ago')), findsOneWidget);
    expect(busLayer(tester).debugHovered, 'LX1');

    await mouse.moveTo(bus + const Offset(200, 200));
    await advance(tester, clock, const Duration(milliseconds: 200));

    expect(_inCard(find.text('to Oxford Circus')), findsNothing);
    expect(busLayer(tester).debugHovered, isNull);
  });

  testWidgets('hovering a stop shows its name at once, and once the pointer '
      'has rested its lines and next two arrivals', (tester) async {
    final now = clock.now;
    client.arrivals.stops[_angel] = [
      arrival('LTZ1', now, due: const Duration(minutes: 3)),
      arrival(
        'LTZ2',
        now,
        lineId: '38',
        destination: 'Victoria',
        due: const Duration(minutes: 6),
      ),
      arrival(
        'LTZ3',
        now,
        destination: 'Euston',
        due: const Duration(minutes: 12),
      ),
    ];
    await pumpApp(tester, client: client, clock: clock, size: _desktop);

    final mouse = await _mouse(tester);
    await mouse.moveTo(screenOf(tester, _stopAt));
    await tester.pump();
    await tester.pump();

    expect(_inCard(find.text('Angel Station')), findsOneWidget);
    expect(_inCard(find.text('to Oxford Circus')), findsNothing);
    expect(client.arrivals.stopRequests, isEmpty);

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(client.arrivals.stopRequests, [_angel]);
    expect(_inCard(find.text('to Oxford Circus')), findsOneWidget);
    expect(_inCard(find.text('to Victoria')), findsOneWidget);
    expect(_inCard(find.text('to Euston')), findsNothing);
    expect(
      _inCard(
        find.descendant(of: find.byType(LineBadge), matching: find.text('38')),
      ),
      findsNWidgets(2),
    );

    await mouse.moveTo(const Offset(1390, 10));
    await settle(tester);
    expect(_inCard(find.text('Angel Station')), findsNothing);
  });

  testWidgets('a hovered stop\'s arrival counts down only until its answer '
      'is old, then holds', (tester) async {
    client.live.heartbeat = true;
    client.arrivals.stops[_angel] = [
      arrival('LTZ1', clock.now, due: const Duration(minutes: 5)),
    ];
    await pumpApp(tester, client: client, clock: clock, size: _desktop);

    final mouse = await _mouse(tester);
    await mouse.moveTo(screenOf(tester, _stopAt));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(_inCard(find.text('5 min')), findsOneWidget);

    await advance(tester, clock, CountdownEta.defaultHoldAfter, step: second);
    expect(_inCard(find.text('4 min')), findsOneWidget);

    await advance(tester, clock, const Duration(minutes: 3), step: second);
    expect(_inCard(find.text('4 min')), findsOneWidget);
    expect(client.arrivals.stopRequests, [_angel]);
  });

  testWidgets('a pointer passing quickly over a stop asks for nothing', (
    tester,
  ) async {
    await pumpApp(tester, client: client, clock: clock, size: _desktop);

    final mouse = await _mouse(tester);
    await mouse.moveTo(screenOf(tester, _stopAt));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_inCard(find.text('Angel Station')), findsOneWidget);

    await mouse.moveTo(const Offset(1390, 10));
    await settle(tester);

    expect(_inCard(find.text('Angel Station')), findsNothing);
    expect(client.arrivals.stopRequests, isEmpty);
  });

  testWidgets('a bus that drives off or goes from under a resting pointer '
      'loses its ring and card', (tester) async {
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    final stream = client.live.latest;
    sendBus('LX1', _busAt);
    await advance(tester, clock, const Duration(seconds: 1));
    final bus = busLayer(tester).debugPositionOf('LX1')!;

    final mouse = await _mouse(tester);
    await mouse.moveTo(bus);
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(busLayer(tester).debugHovered, 'LX1');
    expect(_inCard(find.text('to Oxford Circus')), findsOneWidget);

    // A new fix 300 m east; the pointer stays where it was.
    const east = LatLng(51.5090, -0.1157);
    stream.send(
      delta(
        clock.now,
        vehicles: [
          liveBus(
            'LX1',
            at: east,
            recordedAt: clock.now,
            destination: 'Oxford Circus',
          ),
        ],
      ),
    );
    await advance(tester, clock, const Duration(seconds: 3));
    expect(busLayer(tester).debugPositionOf('LX1'), isNotNull);
    expect(busLayer(tester).debugHovered, isNull);
    expect(_inCard(find.text('to Oxford Circus')), findsNothing);

    await mouse.moveTo(busLayer(tester).debugPositionOf('LX1')!);
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(_inCard(find.text('to Oxford Circus')), findsOneWidget);

    stream.send(delta(clock.now, removed: ['LX1']));
    await advance(tester, clock, const Duration(seconds: 3));
    expect(busLayer(tester).debugPositionOf('LX1'), isNull);
    expect(busLayer(tester).debugHovered, isNull);
    expect(_inCard(find.text('to Oxford Circus')), findsNothing);
  });

  testWidgets('a hovered row whose bus loses its live position drops the '
      'ring at the next poll', (tester) async {
    final now = clock.now;
    client.arrivals.stops[_angel] = [
      arrival(
        'LTZ1',
        now,
        due: const Duration(minutes: 5),
        vehicle: liveBus(
          'LTZ1',
          at: _busAt,
          recordedAt: now,
          destination: 'Oxford Circus',
        ),
      ),
    ];
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    focusService().push(const StopFocus(_angel));
    await advance(tester, clock, const Duration(seconds: 1));
    sendBus('LTZ1', _busAt, recordedAt: now);
    await advance(tester, clock, const Duration(seconds: 1));

    final mouse = await _mouse(tester);
    final row = find.byKey(
      ArrivalRow.keyFor(client.arrivals.stops[_angel]!.single),
    );
    await mouse.moveTo(tester.getCenter(row));
    await advance(tester, clock, const Duration(milliseconds: 100));
    expect(busLayer(tester).debugHovered, 'LTZ1');

    client.arrivals.stops[_angel] = [
      arrival('LTZ1', now, due: const Duration(minutes: 5)),
    ];
    await advance(tester, clock, const Duration(seconds: 31));

    expect(busLayer(tester).debugPositionOf('LTZ1'), isNotNull);
    expect(busLayer(tester).debugHovered, isNull);
  });

  testWidgets('resting on a stop whose arrivals never come, then a new '
      'focus, leaves nothing waiting', (tester) async {
    final silent = _SilentClient();
    catalogue(silent);
    await pumpApp(tester, client: silent, clock: clock, size: _desktop);

    final mouse = await _mouse(tester);
    await mouse.moveTo(screenOf(tester, _stopAt));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(silent.arrivals.stopRequests, [_angel]);

    await mouse.moveTo(const Offset(1390, 10));
    focusService().push(const StopFocus(_angel));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(_inCard(find.text('Angel Station')), findsNothing);
    // The test ends here: a wait still timed would fail it.
  });

  testWidgets('on the focused stop, drawn over the buses, the pointer gets '
      'the stop\'s card, as a click there opens the stop', (tester) async {
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    focusService().push(const StopFocus(_angel));
    await advance(tester, clock, const Duration(seconds: 1));
    // A bus a few metres from the stop, inside the buses' hit radius.
    sendBus('LX1', const LatLng(51.50745, -0.1200));
    await advance(tester, clock, const Duration(seconds: 1));
    final stop = screenOf(tester, _stopAt);
    expect(
      (busLayer(tester).debugPositionOf('LX1')! - stop).distance,
      lessThan(BusLayer.hitRadius),
    );

    final mouse = await _mouse(tester);
    await mouse.moveTo(stop);
    await advance(tester, clock, const Duration(milliseconds: 300));

    expect(_inCard(find.text('Angel Station')), findsOneWidget);
    expect(busLayer(tester).debugHovered, isNull);
  });

  testWidgets('touch never hovers: a finger dragged over a bus leaves no '
      'ring and no card', (tester) async {
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    sendBus('LX1', _busAt);
    await advance(tester, clock, const Duration(seconds: 1));
    final bus = busLayer(tester).debugPositionOf('LX1')!;

    final finger = await tester.startGesture(bus);
    await advance(tester, clock, const Duration(milliseconds: 200));
    await finger.moveBy(const Offset(20, 0));
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(busLayer(tester).debugHovered, isNull);
    expect(_inCard(find.byType(LineBadge)), findsNothing);

    await finger.up();
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(busLayer(tester).debugHovered, isNull);
    expect(_inCard(find.byType(LineBadge)), findsNothing);
  });

  testWidgets('hovering a stop row on a route rings that stop on the map', (
    tester,
  ) async {
    const north = LatLng(51.5110, -0.1200);
    client.network
      ..addStop(
        'north',
        'Kings Cross',
        lat: north.latitude,
        lon: north.longitude,
      )
      ..addRoute(
        '73',
        [_stopAt, north],
        stops: {_angel: _stopAt, 'north': north},
      );
    await pumpApp(tester, client: client, clock: clock, size: _desktop);
    focusService().push(const RouteFocus('73', RouteDirection.outbound));
    await settle(tester);
    expect(find.byKey(StopHoverRing.keyFor(_angel)), findsNothing);

    final mouse = await _mouse(tester);
    await mouse.moveTo(
      tester.getCenter(find.byKey(SpacingStrip.stopKey(_angel))),
    );
    await settle(tester);
    expect(find.byKey(StopHoverRing.keyFor(_angel)), findsOneWidget);
    expect(find.byKey(StopHoverRing.keyFor('north')), findsNothing);

    await mouse.moveTo(
      tester.getCenter(find.byKey(SpacingStrip.stopKey('north'))),
    );
    await settle(tester);
    expect(find.byKey(StopHoverRing.keyFor(_angel)), findsNothing);
    expect(find.byKey(StopHoverRing.keyFor('north')), findsOneWidget);
  });
}
