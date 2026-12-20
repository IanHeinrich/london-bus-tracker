import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// A stop served by 38 and 73, whose own colours differ.
const _apart = 'cx';
const _apartAt = LatLng(51.5080, -0.1270);

/// A stop served by 38 and 30, whose own colours are the same.
const _clash = 'cy';
const _clashAt = LatLng(51.5070, -0.1300);

/// Where 73's and 30's buses are: on their lines, near both stops.
const _bus73At = LatLng(51.5090, -0.1278);
const _bus30At = LatLng(51.5060, -0.1290);
const _bus38At = LatLng(51.5076, -0.1285);

/// The fills the map has drawn line [label]'s badges in.
Set<Color?> _mapFills(WidgetTester tester, String label) => {
  for (final key in busLayer(tester).debugSpriteKeys)
    if (key.label == label) key.fill,
};

/// The colour of [name]'s badge on the stop sheet's arrivals.
Color? _arrivalBadge(WidgetTester tester, String name) => tester
    .widget<LineBadge>(
      find
          .descendant(
            of: find.byType(ArrivalRow),
            matching: find.widgetWithText(LineBadge, name),
          )
          .first,
    )
    .colour;

/// The colour the route line is drawn in at full strength.
Color _routeLine(WidgetTester tester) {
  final colours = {
    for (final line in routePolylines(tester))
      if (line.color.a == 1) line.color,
  };
  expect(colours, hasLength(1), reason: '$colours');
  return colours.single;
}

/// The colour of the bus sheet's line badge.
Color? _busSheetBadge(WidgetTester tester) => tester
    .widget<LineBadge>(
      find.descendant(
        of: find.byType(BusSheet),
        matching: find.byType(LineBadge),
      ),
    )
    .colour;

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    final network = client.network
      ..addLine('38')
      ..addLine('30')
      ..addLine('73')
      ..addStop(
        _apart,
        'Charing Cross',
        lat: _apartAt.latitude,
        lon: _apartAt.longitude,
        lines: ['38', '73'],
      )
      ..addStop(
        _clash,
        'Trafalgar Square',
        lat: _clashAt.latitude,
        lon: _clashAt.longitude,
        lines: ['38', '30'],
      );
    for (final (lineId, from, to) in [
      ('38', const LatLng(51.5078, -0.1400), const LatLng(51.5078, -0.1150)),
      ('73', const LatLng(51.5074, -0.1278), const LatLng(51.5254, -0.1278)),
      ('30', const LatLng(51.5050, -0.1290), const LatLng(51.4900, -0.1290)),
    ]) {
      network.addRoute(
        lineId,
        [from, to],
        stops: {'$lineId-a': from, '$lineId-b': to},
      );
    }
    final now = clock.now;
    client.live.lines['73'] = [
      liveBus('B73', lineId: '73', at: _bus73At, recordedAt: now, s: 500),
    ];
    client.live.lines['30'] = [
      liveBus('B30', lineId: '30', at: _bus30At, recordedAt: now, s: 500),
    ];
    client.arrivals.journeys['B73'] = busJourney(
      now,
      vehicle: client.live.lines['73']!.single,
    );
  });

  void sendBuses() {
    client.live.latest.send(
      snapshot(clock.now, [
        liveBus(
          'B73',
          lineId: '73',
          at: _bus73At,
          recordedAt: clock.now,
          s: 500,
        ),
        liveBus(
          'B38',
          lineId: '38',
          at: _bus38At,
          recordedAt: clock.now,
          s: 500,
        ),
        liveBus(
          'B30',
          lineId: '30',
          at: _bus30At,
          recordedAt: clock.now,
          s: 500,
        ),
      ]),
    );
  }

  /// Opens [naptanId] with a bus due on each of its lines, and the buses
  /// on the map.
  Future<void> openStop(WidgetTester tester, String naptanId) async {
    final now = clock.now;
    client.arrivals.stops[_apart] = [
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
    client.arrivals.stops[_clash] = [
      arrival(
        'B30',
        now,
        due: const Duration(minutes: 2),
        lineId: '30',
        destination: 'Somewhere',
      ),
      arrival(
        'B38',
        now,
        due: const Duration(minutes: 5),
        lineId: '38',
        destination: 'Somewhere',
      ),
    ];
    await tester.tap(
      find.byKey(StopLayer.keyFor(naptanId)),
      warnIfMissed: false,
    );
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(currentFocus(), StopFocus(naptanId));
    sendBuses();
    await advance(tester, clock, const Duration(seconds: 1));
  }

  /// Opens the route of [name]'s badge on the stop sheet.
  Future<void> tapArrivalBadge(WidgetTester tester, String name) async {
    final badge = find
        .descendant(
          of: find.byType(ArrivalRow),
          matching: find.widgetWithText(LineBadge, name),
        )
        .first;
    await tester.ensureVisible(badge);
    await advance(tester, clock, const Duration(seconds: 1));
    await tester.tap(badge);
    await advance(tester, clock, const Duration(milliseconds: 500));
    sendBuses();
    await advance(tester, clock, const Duration(seconds: 1));
  }

  /// Opens [lineId]'s route from search, from Nearby.
  Future<void> searchRoute(WidgetTester tester, String lineId) async {
    focusService().reset();
    await advance(tester, clock, const Duration(milliseconds: 500));
    await tester.tap(find.text('Search stops or routes'));
    await advance(tester, clock, const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField), lineId);
    await tester.pump(const Duration(milliseconds: 300));
    await advance(tester, clock, const Duration(seconds: 1));
    await tester.tap(find.text('Route ${lineId.toUpperCase()}'));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(currentFocus(), RouteFocus(lineId, RouteDirection.outbound));
    sendBuses();
    await advance(tester, clock, const Duration(seconds: 1));
  }

  /// Shows the route sheet's strip.
  Future<void> raiseSheet(WidgetTester tester, String name) async {
    await tester.drag(find.text('Route $name'), const Offset(0, -300));
    await advance(tester, clock, const Duration(seconds: 1));
  }

  testWidgets('a line keeps its own colour at a stop, on its route opened '
      'from there, on a bus opened from the route, and on its route opened '
      'fresh from search', (tester) async {
    await pumpApp(tester, client: client, clock: clock);
    final colour = LineColours.ofLine('73');
    expect(colour, isNot(LineColours.ofLine('38')));

    await openStop(tester, _apart);
    expect(_arrivalBadge(tester, '73'), colour);
    expect(_mapFills(tester, '73'), contains(colour));

    await tapArrivalBadge(tester, '73');
    expect(
      currentFocus(),
      const RouteFocus('73', RouteDirection.outbound),
    );
    expect(_routeLine(tester), colour);
    expect(_mapFills(tester, '73'), contains(colour));

    await tapBus(tester, 'B73');
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(currentFocus(), const BusFocus('B73'));
    sendBuses();
    await advance(tester, clock, const Duration(seconds: 1));
    expect(_busSheetBadge(tester), colour);
    expect(_mapFills(tester, '73'), contains(colour));
    expect(_routeLine(tester), colour);

    await searchRoute(tester, '73');
    expect(_routeLine(tester), colour);
    expect(_mapFills(tester, '73'), contains(colour));
  });

  testWidgets('two lines whose colours clash at a stop are drawn apart; the '
      'second keeps its stop colour on its route opened from the stop and '
      'back, and its own on its route opened fresh', (tester) async {
    await pumpApp(tester, client: client, clock: clock);
    expect(LineColours.ofLine('30'), LineColours.ofLine('38'));

    await openStop(tester, _clash);
    final first = _arrivalBadge(tester, '38');
    final second = _arrivalBadge(tester, '30');
    expect(first, LineColours.ofLine('38'));
    expect(second, isNot(first));
    expect(_mapFills(tester, '38'), contains(first));
    expect(_mapFills(tester, '30'), contains(second));

    await tapArrivalBadge(tester, '30');
    expect(
      currentFocus(),
      const RouteFocus('30', RouteDirection.outbound),
    );
    expect(_routeLine(tester), second);
    expect(_mapFills(tester, '30'), contains(second));
    await raiseSheet(tester, '30');
    expect(stripPillFill(tester, 'B30', '30'), second);

    focusService().pop();
    await advance(tester, clock, const Duration(milliseconds: 500));
    expect(currentFocus(), const StopFocus(_clash));
    sendBuses();
    await advance(tester, clock, const Duration(seconds: 1));
    expect(_arrivalBadge(tester, '38'), first);
    expect(_arrivalBadge(tester, '30'), second);
    expect(_mapFills(tester, '30'), contains(second));

    await searchRoute(tester, '30');
    expect(_routeLine(tester), LineColours.ofLine('30'));
    expect(_mapFills(tester, '30'), contains(LineColours.ofLine('30')));
  });
}
