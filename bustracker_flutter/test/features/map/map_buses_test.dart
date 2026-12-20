import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/synthetic_bus_fleet.dart';
import 'package:bustracker_flutter/ui/common/fps_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _onScreen = [
  BusMarker(
    id: 'a',
    label: '73',
    position: LatLng(51.5074, -0.1278),
    heading: 45,
  ),
  BusMarker(
    id: 'b',
    label: '476',
    position: LatLng(51.5110, -0.1230),
    heading: 200,
    variant: BusVariant.stuck,
    endsEarly: true,
  ),
  BusMarker(
    id: 'c',
    label: '30',
    position: LatLng(51.5040, -0.1330),
    heading: 300,
    variant: BusVariant.ghost,
  ),
];

/// Well outside the map's first view.
const _offScreen = BusMarker(
  id: 'far',
  label: '1',
  position: LatLng(51.70, 0.20),
  heading: 0,
);

String? _selected(WidgetTester tester) =>
    tester.widget<BusLayer>(find.byType(BusLayer)).selectedId;

/// Taps at [point] and waits out the map's double-tap delay.
Future<void> _tapMap(WidgetTester tester, Offset point) async {
  await tester.tapAt(point);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the map draws the buses on screen and only repaints when '
      'they change', (tester) async {
    final buses = StaticBusPositions([..._onScreen, _offScreen]);
    await pumpApp(tester, buses: buses);

    expect(find.byType(BusLayer), findsOneWidget);
    expect(busLayer(tester).debugDrawnCount, 3);
    expect(tester.binding.hasScheduledFrame, isFalse);

    buses.markers = [_onScreen.first];
    await tester.pump();

    expect(busLayer(tester).debugDrawnCount, 1);
  });

  testWidgets('tapping near a bus selects it, and tapping empty map clears '
      'the selection', (tester) async {
    await pumpApp(tester, buses: StaticBusPositions(_onScreen));
    expect(_selected(tester), isNull);

    final b = screenOf(tester, _onScreen[1].position);
    await _tapMap(tester, b + const Offset(14, 10));
    expect(_selected(tester), 'b');

    final a = screenOf(tester, _onScreen[0].position);
    await _tapMap(tester, a + const Offset(-6, 4));
    expect(_selected(tester), 'a');

    await _tapMap(tester, const Offset(40, 150));
    expect(_selected(tester), isNull);
  });

  const badges = {
    Brightness.light: Color(0xFF1C1F24),
    Brightness.dark: Color(0xFFECEEF1),
  };

  for (final brightness in Brightness.values) {
    testWidgets('a ${brightness.name} phone draws ${brightness.name} badges', (
      tester,
    ) async {
      await pumpApp(
        tester,
        brightness: brightness,
        buses: StaticBusPositions(_onScreen),
      );

      final layer = busLayer(tester);
      expect(layer.debugColors!.brightness, brightness);
      expect(layer.debugColors!.badge, badges[brightness]);
      expect(layer.debugSpriteKeys, isNotEmpty);
      expect(
        layer.debugSpriteKeys.map((key) => key.brightness),
        everyElement(brightness),
      );
    });
  }

  testWidgets('the phone turning dark redraws the badges for the night', (
    tester,
  ) async {
    await pumpApp(tester, buses: StaticBusPositions(_onScreen));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await settle(tester);

    final layer = busLayer(tester);
    expect(layer.debugColors!.brightness, Brightness.dark);
    expect(
      layer.debugSpriteKeys.map((key) => key.brightness),
      contains(Brightness.dark),
    );
  });

  testWidgets('stress mode animates 50 made-up buses with the frame-time '
      'readout', (tester) async {
    await pumpApp(tester, buses: SyntheticBusFleet(count: 50), showFps: true);

    expect(find.byType(FpsOverlay), findsOneWidget);
    await pumpFrames(tester, 30);

    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isTrue);
    expect(busLayer(tester).debugDrawnCount, inInclusiveRange(1, 50));
  });
}
