import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// The app's map focus: what the map and its sheets are showing.
MapFocusService focusService() => locator<MapFocusService>();

/// What the map is focused on now.
MapFocus currentFocus() => focusService().current;

/// The map's layer of buses.
BusLayerState busLayer(WidgetTester tester) =>
    tester.state<BusLayerState>(find.byType(BusLayer));

/// The map's camera as it is now.
MapCamera mapCamera(WidgetTester tester) =>
    MapCamera.of(tester.element(find.byType(BusLayer)));

/// The map's controller, to move it as a rider's pan or zoom would.
MapController mapController(WidgetTester tester) =>
    MapController.of(tester.element(find.byType(BusLayer)));

/// Where [position] is on screen.
Offset screenOf(WidgetTester tester, LatLng position) =>
    mapCamera(tester).latLngToScreenOffset(position);

/// The height of the part of the map above a sheet at its opening size.
double clearHeight(WidgetTester tester) =>
    mapCamera(tester).nonRotatedSize.height * (1 - MapSheet.initialFraction);

/// The middle of the part of the map above a sheet at its opening size.
Offset clearCentre(WidgetTester tester) => Offset(
  mapCamera(tester).nonRotatedSize.width / 2,
  clearHeight(tester) / 2,
);

/// Expects [point] in the middle of the part of the map above a sheet at
/// its opening size.
void expectInClearCentre(WidgetTester tester, LatLng point) {
  final at = screenOf(tester, point);
  expect((at - clearCentre(tester)).distance, lessThan(1), reason: '$at');
}

/// The buses the map has to draw now, by plate.
Map<String, BusMarker> busMarkers(WidgetTester tester) => {
  for (final marker
      in tester
          .widget<BusLayer>(find.byType(BusLayer))
          .buses
          .markersAt(Duration.zero))
    marker.id: marker,
};

/// How each of those buses is drawn, by plate.
Map<String, BusVariant> busVariants(WidgetTester tester) => {
  for (final MapEntry(:key, :value) in busMarkers(tester).entries)
    key: value.variant,
};

/// How far off a bus's middle [tapBus] lands, as a finger does: well inside
/// [BusLayer.hitRadius].
const _fingerSlip = Offset(6, 4);

/// Taps bus [plate] where the map last drew it.
Future<void> tapBus(WidgetTester tester, String plate) async {
  final at = busLayer(tester).debugPositionOf(plate);
  expect(at, isNotNull, reason: '$plate is not drawn');
  await tester.tapAt(at! + _fingerSlip);
}

/// The fill of bus [plate]'s pill, reading [lineName], on the route sheet's
/// strip.
Color? stripPillFill(WidgetTester tester, String plate, String lineName) {
  final pill = find.ancestor(
    of: find.descendant(
      of: find.byKey(SpacingStrip.busKey(plate)),
      matching: find.text(lineName),
    ),
    matching: find.byType(Container),
  );
  final decoration = tester.widget<Container>(pill.first).decoration;
  return (decoration as BoxDecoration?)?.color;
}

/// [letter] drawn by the stop layers, not in the sheet's list.
Finder stopLetter(String letter) =>
    find.descendant(of: find.byType(StopLayer), matching: find.text(letter));

/// The lines the focused route or line draws on the map.
List<Polyline> routePolylines(WidgetTester tester) => tester
    .widget<PolylineLayer>(
      find.descendant(
        of: find.byType(RouteLineLayer),
        matching: find.byType(PolylineLayer),
      ),
    )
    .polylines;
