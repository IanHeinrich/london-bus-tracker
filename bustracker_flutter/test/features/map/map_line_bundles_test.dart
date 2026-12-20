import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show strandOffset;
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/line_bundle_layer/line_bundle_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// The focused stop, P, where 38 and 73 both start north. They share the
/// road to Q, about 670 m on; there 73 carries on north to R and 38 turns
/// east to S.
const _p = LatLng(51.5074, -0.1278);
const _q = LatLng(51.5134, -0.1278);
const _r = LatLng(51.5254, -0.1278);
const _s = LatLng(51.5134, -0.1100);

const _line38 = ('38', RouteDirection.outbound);
const _line73 = ('73', RouteDirection.outbound);

/// A second stop, B, west of P, served by 12 and 88.
const _b = LatLng(51.5074, -0.1350);
const _line12 = ('12', RouteDirection.outbound);
const _line88 = ('88', RouteDirection.outbound);

LineBundleLayerState _bundles(WidgetTester tester) =>
    tester.state<LineBundleLayerState>(find.byType(LineBundleLayer));

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    client.network
      ..addLine('38')
      ..addLine('73')
      ..addStop(
        'p',
        'Stop p',
        lat: _p.latitude,
        lon: _p.longitude,
        letter: 'P',
        lines: ['38', '73'],
      )
      ..addRoute('38', [_p, _q, _s], stops: {'p': _p, 'q': _q, 's': _s})
      ..addRoute('73', [_p, _r], stops: {'p': _p, 'q': _q, 'r': _r});
  });

  Future<void> openStop(WidgetTester tester) async {
    await pumpApp(tester, client: client, clock: clock);
    client.arrivals.stops['p'] = [];
    await tester.tap(find.byKey(StopLayer.keyFor('p')));
    await advance(tester, clock, const Duration(milliseconds: 500));
  }

  testWidgets('lines sharing stops at a stop are drawn as strands of one '
      'bundle in the sheet\'s order, each going on alone where it leaves', (
    tester,
  ) async {
    await openStop(tester);

    expect(find.byType(RouteLineLayer), findsNothing);
    final layer = _bundles(tester);
    expect(layer.debugBundles, [
      [_line38, _line73],
      [_line38],
      [_line73],
    ]);
    expect(layer.debugStrandPaths, hasLength(4));
  });

  testWidgets('the chips narrow the lines to one, drawn as a single path, '
      'and All bundles them again', (tester) async {
    await openStop(tester);
    expect(find.byType(LineBundleLayer), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('line-filter:73')));
    await advance(tester, clock, const Duration(milliseconds: 200));

    expect(find.byType(LineBundleLayer), findsNothing);
    final lines = routePolylines(tester);
    expect(lines, hasLength(2));
    // The faint 38 underneath, the bold 73 on top.
    expect(lines.first.color.a, lessThan(1));
    expect(lines.last.color, LineColours.ofLine('73'));
    expect(lines.last.strokeWidth, greaterThan(lines.first.strokeWidth));

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(_bundles(tester).debugBundles.first, [_line38, _line73]);
  });

  testWidgets('a pan moves the strands without building them again; a zoom '
      'builds them again', (tester) async {
    await openStop(tester);
    final layer = _bundles(tester);
    final builds = layer.debugPathBuilds;
    expect(layer.debugStrandPaths, hasLength(4));
    final camera = mapController(tester).camera;

    mapController(tester).move(
      LatLng(camera.center.latitude + 0.002, camera.center.longitude + 0.003),
      camera.zoom,
    );
    await advance(tester, clock, const Duration(milliseconds: 200));

    expect(_bundles(tester).debugPathBuilds, builds);

    mapController(tester).move(camera.center, camera.zoom + 1);
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(_bundles(tester).debugPathBuilds, builds + 1);
  });

  testWidgets("another stop's lines replace the last ones at once, each "
      'drawn as it loads without waiting for the slowest', (tester) async {
    final network = client.network
      ..addLine('12')
      ..addLine('88')
      ..addStop(
        'b',
        'Stop b',
        lat: _b.latitude,
        lon: _b.longitude,
        lines: ['12', '88'],
      )
      ..addRoute('12', [_b, const LatLng(51.5200, -0.1350)])
      ..addRoute('88', [_b, const LatLng(51.5074, -0.1500)]);
    final slow = Completer<void>();
    network.shapeHolds[_line88] = slow.future;
    await openStop(tester);
    expect(_bundles(tester).debugBundles.first, [_line38, _line73]);

    focusService().replace(const StopFocus('b'));
    for (var frame = 0; frame < 10; frame++) {
      await advance(tester, clock, const Duration(milliseconds: 50));
      final layer = find.byType(LineBundleLayer);
      if (layer.evaluate().isEmpty) continue;
      final drawn = [..._bundles(tester).debugBundles.expand((lines) => lines)];
      expect(drawn, isNot(contains(_line38)), reason: 'frame $frame');
      expect(drawn, isNot(contains(_line73)), reason: 'frame $frame');
    }
    expect(_bundles(tester).debugBundles, [
      [_line12],
    ]);
    expect(_bundles(tester).debugStrandPaths, hasLength(1));

    slow.complete();
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(_bundles(tester).debugBundles, [
      [_line12],
      [_line88],
    ]);
  });

  testWidgets('a line whose stops failed to load is drawn on its own, and '
      'joins its bundle once they load on the retry', (tester) async {
    client.network.routeStopsError = const ServerpodClientNetworkException(
      'offline',
    );
    await openStop(tester);
    expect(_bundles(tester).debugBundles, [
      [_line38],
      [_line73],
    ]);

    client.network.routeStopsError = null;
    await advance(tester, clock, const Duration(seconds: 31));
    expect(_bundles(tester).debugBundles, [
      [_line38, _line73],
      [_line38],
      [_line73],
    ]);
  });

  testWidgets('each strand starts where the camera puts the road, offset '
      'to its side, after a pan and after a zoom between steps', (
    tester,
  ) async {
    await openStop(tester);
    final layer = _bundles(tester);
    expect(layer.debugBundles.first, [_line38, _line73]);

    void expectPlaced(String when) {
      final camera = mapController(tester).camera;
      const step = LineBundleLayer.zoomStep;
      final built = (camera.zoom / step).round() * step;
      final scale = camera.getZoomScale(camera.zoom, built);
      final road = camera.latLngToScreenOffset(_p);
      for (var i = 0; i < 2; i++) {
        // The shared road runs north, up the screen, so a strand's offset
        // to the left of travel is to the west.
        final expected = Offset(
          road.dx - strandOffset(i, 2, LineBundleLayer.strandWidth) * scale,
          road.dy,
        );
        final drawn = layer.debugStrandStart(0, i)!;
        expect(
          (drawn - expected).distance,
          lessThan(0.01),
          reason: '$when, strand $i at $drawn, expected $expected',
        );
      }
    }

    expectPlaced('opened');
    final camera = mapController(tester).camera;
    mapController(tester).move(
      LatLng(camera.center.latitude + 0.002, camera.center.longitude + 0.003),
      camera.zoom,
    );
    await advance(tester, clock, const Duration(milliseconds: 200));
    expectPlaced('panned');

    mapController(tester).move(camera.center, camera.zoom + 0.6);
    await advance(tester, clock, const Duration(milliseconds: 200));
    expectPlaced('zoomed');
  });
}
