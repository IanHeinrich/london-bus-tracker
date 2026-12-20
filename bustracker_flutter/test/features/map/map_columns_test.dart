import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/features/search/widgets/search_results/search_results_list.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// A big desktop window, with room for two columns.
const _big = Size(1600, 1000);

/// A desktop window with room for one column only.
const _small = Size(1100, 800);

const _angel = '490000007F';

/// Angel Station, east of the map's first centre.
const _stopAt = LatLng(51.5074, -0.1200);

/// Upper Street, west of Angel Station.
const _upperAt = LatLng(51.5080, -0.1240);

/// Where the buses are: a little north of the stop.
const _busAt = LatLng(51.5090, -0.1200);

/// [finder] in the arrival row of the bus [plate].
Finder _inRow(String plate, Finder finder) => find.descendant(
  of: find.byKey(ValueKey('arrival:$plate:trip-$plate')),
  matching: finder,
);

/// [finder] in the Nearby sheet.
Finder _inNearby(Finder finder) =>
    find.descendant(of: find.byType(NearbySheet), matching: finder);

/// The X of the sheet [sheet].
Finder _closeOf(Type sheet) =>
    find.descendant(of: find.byType(sheet), matching: find.byTooltip('Close'));

void main() {
  late FakeClient client;
  late FakeClock clock;

  /// Catalogues Angel Station, served by [lines].
  void addAngel({List<String> lines = const []}) => client.network.addStop(
    _angel,
    'Angel Station',
    lat: _stopAt.latitude,
    lon: _stopAt.longitude,
    letter: 'F',
    lines: lines,
  );

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    addAngel();
    client.network.addStop(
      'upper',
      'Upper Street',
      lat: _upperAt.latitude,
      lon: _upperAt.longitude,
    );
    final now = clock.now;
    client.arrivals.stops[_angel] = [
      arrival('LTZ1001', now, due: const Duration(minutes: 3)),
      arrival('LTZ2002', now, due: const Duration(minutes: 8)),
    ];
  });

  /// Starts the app on a [size] window with both buses live, and opens
  /// Angel Station from Nearby.
  Future<void> openStop(
    WidgetTester tester,
    Size size, {
    FakeLocation? location,
  }) async {
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      size: size,
      location: location,
    );
    client.live.latest.send(
      snapshot(clock.now, [
        for (final plate in ['LTZ1001', 'LTZ2002'])
          liveBus(
            plate,
            at: _busAt,
            recordedAt: clock.now,
            destination: 'Oxford Circus',
          ),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    await tester.tap(find.text('Angel Station'));
    await advance(tester, clock, const Duration(seconds: 2));
    expect(currentFocus(), const StopFocus(_angel));
  }

  /// Opens the bus [plate] from its row in the stop's arrivals.
  Future<void> openBus(WidgetTester tester, String plate) async {
    await tester.tap(_inRow(plate, find.text('to Oxford Circus')));
    await advance(tester, clock, const Duration(seconds: 2));
    expect(currentFocus(), BusFocus(plate, fromStop: _angel));
  }

  for (final (name, size) in [
    ('a big window', _big),
    ('a 1440 by 900 window', const Size(1440, 900)),
  ]) {
    testWidgets('on $name a stop opens beside Nearby, and a bus opened from '
        'the stop beside its arrivals', (tester) async {
      await openStop(tester, size);

      expect(find.byType(NearbySheet), findsOneWidget);
      expect(find.byType(StopSheet), findsOneWidget);
      // Nearby holds still beside the stop as the camera goes to it.
      expect(_inNearby(find.text('Angel Station')), findsOneWidget);

      await openBus(tester, 'LTZ1001');

      expect(find.byType(NearbySheet), findsNothing);
      expect(find.byType(StopSheet), findsOneWidget);
      expect(find.byType(BusSheet), findsOneWidget);
      expect(find.text('Bus LTZ1001'), findsOneWidget);
      expect(_inRow('LTZ2002', find.text('to Oxford Circus')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('picking another bus in the stop column swaps the bus column, '
      'and back from it leaves the stop without a bus', (tester) async {
    await openStop(tester, _big);
    await openBus(tester, 'LTZ1001');

    await openBus(tester, 'LTZ2002');

    expect(focusService().stack, const [
      NearbyFocus(),
      StopFocus(_angel),
      BusFocus('LTZ2002', fromStop: _angel),
    ]);
    expect(find.byType(BusSheet), findsOneWidget);
    expect(find.text('Bus LTZ2002'), findsOneWidget);
    expect(find.text('Bus LTZ1001'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, const [NearbyFocus(), StopFocus(_angel)]);
    expect(find.byType(BusSheet), findsNothing);
    expect(find.byType(StopSheet), findsOneWidget);
    // The stop's sheet, open all along, tells the map its lines again.
    expect(focusService().stopLines.value?.lineIds, ['73']);
  });

  testWidgets('picking another stop in the Nearby column swaps the stop '
      'column', (tester) async {
    // Nearby lists the stops round the rider, wherever the map goes.
    await openStop(tester, _big, location: FakeLocation(position: _stopAt));

    await tester.tap(
      find.descendant(
        of: find.byType(NearbySheet),
        matching: find.text('Upper Street'),
      ),
    );
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, const [NearbyFocus(), StopFocus('upper')]);
    expect(find.byType(NearbySheet), findsOneWidget);
    expect(find.byType(StopSheet), findsOneWidget);
  });

  testWidgets('the second column\'s X closes that column only; the first '
      'column\'s X closes every focus', (tester) async {
    // Nearby lists the stops round the rider, wherever the map goes.
    await openStop(tester, _big, location: FakeLocation(position: _stopAt));
    await openBus(tester, 'LTZ1001');

    await tester.tap(_closeOf(BusSheet));
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, const [NearbyFocus(), StopFocus(_angel)]);
    expect(find.byType(BusSheet), findsNothing);

    await tester.tap(_closeOf(StopSheet));
    await advance(tester, clock, const Duration(seconds: 2));

    expect(currentFocus(), const NearbyFocus());
    expect(find.byType(StopSheet), findsNothing);
    expect(find.byType(NearbySheet), findsOneWidget);

    await tester.tap(_inNearby(find.text('Angel Station')));
    await advance(tester, clock, const Duration(seconds: 2));
    await openBus(tester, 'LTZ1001');

    await tester.tap(_closeOf(StopSheet));
    await advance(tester, clock, const Duration(seconds: 2));

    expect(currentFocus(), const NearbyFocus());
    expect(find.byType(BusSheet), findsNothing);
  });

  testWidgets('a stop keeps its line filter beside a bus opened from it, '
      'and gives it back to the map when the bus closes', (tester) async {
    addAngel(lines: ['38', '73']);
    client.arrivals.stops[_angel]!.add(
      arrival(
        'LTZ3003',
        clock.now,
        due: const Duration(minutes: 5),
        lineId: '38',
      ),
    );
    await openStop(tester, _big);
    await tester.tap(find.byKey(const ValueKey('line-filter:38')));
    await advance(tester, clock, const Duration(seconds: 1));
    expect(_inRow('LTZ1001', find.text('to Oxford Circus')), findsNothing);

    await tester.tap(_inRow('LTZ3003', find.text('to Oxford Circus')));
    await advance(tester, clock, const Duration(seconds: 2));
    expect(currentFocus(), const BusFocus('LTZ3003', fromStop: _angel));

    expect(find.byType(BusSheet), findsOneWidget);
    expect(_inRow('LTZ3003', find.text('to Oxford Circus')), findsOneWidget);
    expect(_inRow('LTZ1001', find.text('to Oxford Circus')), findsNothing);

    await tester.tap(_closeOf(BusSheet));
    await advance(tester, clock, const Duration(seconds: 2));

    expect(currentFocus(), const StopFocus(_angel));
    expect(focusService().stopLines.value?.filter, '38');
    expect(_inRow('LTZ1001', find.text('to Oxford Circus')), findsNothing);
  });

  testWidgets('a search result chosen with Nearby in the first column opens '
      'in place of the second', (tester) async {
    await openStop(tester, _big);

    await tester.enterText(find.byType(TextField), 'upper');
    await tester.pump(const Duration(milliseconds: 300));
    await advance(tester, clock, const Duration(seconds: 1));
    await tester.tap(
      find.descendant(
        of: find.byType(SearchResultsList),
        matching: find.text('Upper Street'),
      ),
    );
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, const [NearbyFocus(), StopFocus('upper')]);
    expect(find.byType(NearbySheet), findsOneWidget);
    expect(find.byType(StopSheet), findsOneWidget);
  });

  testWidgets('a route beside a stop opened from it draws its line in the '
      'colour the stop gives it', (tester) async {
    // 5 has 25's own colour, so at this stop 25 takes the next one.
    addAngel(lines: ['5', '25']);
    client.network
      ..addLine('5')
      ..addLine('25')
      ..addRoute(
        '25',
        [_upperAt, _stopAt],
        stops: {'upper': _upperAt, _angel: _stopAt},
      );
    expect(LineColours.stableSlot('5'), LineColours.stableSlot('25'));
    await pumpApp(tester, client: client, clock: clock, size: _big);
    focusService().push(const RouteFocus('25', RouteDirection.outbound));
    await advance(tester, clock, const Duration(seconds: 2));
    final own = tester.widget<SpacingStrip>(find.byType(SpacingStrip)).colour;
    expect(own, LineColours.of(LineColours.stableSlot('25')));

    await tester.tap(find.byKey(SpacingStrip.stopKey(_angel)));
    await advance(tester, clock, const Duration(seconds: 2));

    expect(currentFocus(), const StopFocus(_angel));
    final atStop = LineColours.of(LineColours.slotsAt(['5', '25'])['25']!);
    expect(atStop, isNot(own));
    expect(
      tester.widget<SpacingStrip>(find.byType(SpacingStrip)).colour,
      atStop,
    );
  });

  testWidgets('a selected bus is followed in the middle of the map right of '
      'both columns', (tester) async {
    await openStop(tester, _big);
    await openBus(tester, 'LTZ1001');
    await advance(tester, clock, const Duration(seconds: 2));

    final clearLeft = SidePanelSize.forWindow(_big).twoColumnCover;
    final drawn = busLayer(tester).debugPositionOf('LTZ1001');
    expect(drawn, isNotNull);
    expect(drawn!.dx, closeTo((clearLeft + _big.width) / 2, 1));
    expect(drawn.dy, closeTo(_big.height / 2, 1));
  });

  testWidgets('on a smaller desktop window the same steps show one panel '
      'with back', (tester) async {
    await openStop(tester, _small);

    expect(find.byType(NearbySheet), findsNothing);
    expect(find.byType(StopSheet), findsOneWidget);

    await openBus(tester, 'LTZ1001');

    expect(find.byType(StopSheet), findsNothing);
    expect(find.byType(BusSheet), findsOneWidget);
    final clearLeft = SidePanelSize.forWindow(_small).cover;
    final drawn = busLayer(tester).debugPositionOf('LTZ1001');
    expect(drawn!.dx, closeTo((clearLeft + _small.width) / 2, 1));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await advance(tester, clock, const Duration(seconds: 2));

    expect(currentFocus(), const StopFocus(_angel));
    expect(find.byType(StopSheet), findsOneWidget);
    expect(find.byType(BusSheet), findsNothing);
  });

  testWidgets('resizing across the two-column size keeps the focus stack', (
    tester,
  ) async {
    await openStop(tester, _big);
    await openBus(tester, 'LTZ1001');
    final stack = List.of(focusService().stack);

    tester.view.physicalSize = _small;
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, stack);
    expect(find.byType(StopSheet), findsNothing);
    expect(find.byType(BusSheet), findsOneWidget);

    tester.view.physicalSize = _big;
    await advance(tester, clock, const Duration(seconds: 2));

    expect(focusService().stack, stack);
    expect(find.byType(StopSheet), findsOneWidget);
    expect(find.byType(BusSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with Nearby out of sight, `/` goes back to Nearby and puts '
      'the typing in its search', (tester) async {
    await openStop(tester, _big);
    await openBus(tester, 'LTZ1001');

    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
    await advance(tester, clock, const Duration(seconds: 1));

    expect(currentFocus(), const NearbyFocus());
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.focusNode?.hasFocus, isTrue);
  });
}
