import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fake_client.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// A desktop browser window, too narrow for two side panel columns.
const _desktop = Size(1200, 900);

/// A phone on its side.
const _landscapePhone = Size(915, 412);

/// About 600 m west of the map's first centre.
const _west = LatLng(51.5074, -0.1365);

/// A stop at [_west]: in view, but near the panel.
void _addWestStop(FakeClient client) => client.network.addStop(
  'west',
  'Trafalgar Square',
  lat: _west.latitude,
  lon: _west.longitude,
  letter: 'W',
);

/// Opens the stop [_addWestStop] added from Nearby.
Future<void> _openWestStop(WidgetTester tester) async {
  await tester.tap(find.text('Trafalgar Square'));
  await tester.pumpAndSettle();
  expect(currentFocus(), const StopFocus('west'));
}

void main() {
  late FakeClient client;

  setUp(() => client = FakeClient());

  testWidgets('on a desktop window a stop opened from Nearby is centred in '
      'the part of the map right of the panel', (tester) async {
    _addWestStop(client);
    await pumpApp(tester, client: client, size: _desktop);

    await _openWestStop(tester);

    expect(find.byType(DraggableScrollableSheet), findsNothing);
    final at = screenOf(tester, _west);
    final clearLeft = SidePanelSize.forWindow(_desktop).cover;
    expect(at.dx, closeTo((clearLeft + _desktop.width) / 2, 1));
    expect(at.dy, closeTo(_desktop.height / 2, 1));
  });

  testWidgets('a window widened past the breakpoint swaps the sheet for '
      'the panel and back, keeping the map where it was', (tester) async {
    await pumpApp(tester, client: client);
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    final centre = mapCamera(tester).center;

    tester.view.physicalSize = _desktop;
    await settle(tester);
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    expect(mapCamera(tester).center, centre);

    tester.view.physicalSize = const Size(400, 800);
    await settle(tester);
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
    expect(mapCamera(tester).center, centre);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone on its side gets the side panel, and its list '
      'scrolls in the short window', (tester) async {
    for (var i = 0; i < 12; i++) {
      client.network.addStop(
        'stop$i',
        'Stop $i',
        lat: 51.5074 + i * 0.0003,
        lon: -0.1278,
      );
    }
    await pumpApp(tester, client: client, size: _landscapePhone);

    expect(find.byType(DraggableScrollableSheet), findsNothing);
    expect(find.text('Nearby'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final list = find.descendant(
      of: find.byType(NearbySheet),
      matching: find.byType(Scrollable),
    );
    expect(tester.state<ScrollableState>(list).position.pixels, 0);
    await tester.drag(find.text('Nearby'), const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(list).position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('collapsing the panel hides the sheet and centres a stop in '
      'the full map; a new focus opens it again', (tester) async {
    _addWestStop(client);
    await pumpApp(tester, client: client, size: _desktop);
    await _openWestStop(tester);

    await tester.tap(find.byTooltip('Hide panel'));
    await tester.pumpAndSettle();

    expect(find.byType(StopSheet), findsNothing);
    final at = screenOf(tester, _west);
    expect(at.dx, closeTo(_desktop.width / 2, 1));
    expect(at.dy, closeTo(_desktop.height / 2, 1));

    await tester.tap(find.byTooltip('Show panel'));
    await tester.pumpAndSettle();
    expect(find.byType(StopSheet), findsOneWidget);
    final back = screenOf(tester, _west);
    final clearLeft = SidePanelSize.forWindow(_desktop).cover;
    expect(back.dx, closeTo((clearLeft + _desktop.width) / 2, 1));

    await tester.tap(find.byTooltip('Hide panel'));
    await tester.pumpAndSettle();
    focusService().pop();
    await tester.pumpAndSettle();
    expect(find.byType(NearbySheet), findsOneWidget);
  });

  testWidgets('Esc goes back from a stop to Nearby', (tester) async {
    _addWestStop(client);
    await pumpApp(tester, client: client, size: _desktop);
    await _openWestStop(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(currentFocus(), const NearbyFocus());
    expect(find.byType(NearbySheet), findsOneWidget);
  });

  testWidgets('zoom in zooms the map by one about the middle of the part '
      'beside the panel', (tester) async {
    await pumpApp(tester, client: client, size: _desktop);
    final before = mapCamera(tester);
    final clear = Offset(
      (SidePanelSize.forWindow(_desktop).cover + _desktop.width) / 2,
      _desktop.height / 2,
    );
    final middle = before.screenOffsetToLatLng(clear);

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();

    final after = mapCamera(tester);
    expect(after.zoom, closeTo(before.zoom + 1, 1e-9));
    final at = after.latLngToScreenOffset(middle);
    expect(at.dx, closeTo(clear.dx, 1));
    expect(at.dy, closeTo(clear.dy, 1));
  });
}
