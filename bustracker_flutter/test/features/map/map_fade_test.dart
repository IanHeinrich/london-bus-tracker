import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _centre = LatLng(51.5074, -0.1278);
const _busAt = LatLng(51.5090, -0.1290);

/// The bus layer's opacity, as its widgets set it.
double _busOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.descendant(
        of: find.byType(BusLayer),
        matching: find.byType(Opacity),
      ),
    )
    .opacity;

/// The opacity of the stops' markers, as their widgets set it.
double _stopOpacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.descendant(
        of: find.byType(StopLayer),
        matching: find.ancestor(
          of: find.byKey(StopLayer.plainKeyFor('near')),
          matching: find.byType(FadeTransition),
        ),
      ),
    )
    .opacity
    .value;

/// A frame's step at about 60 a second, fine enough to see a fade.
const _frame = Duration(milliseconds: 16);

LiveUpdate _snapshot(DateTime now) => snapshot(now, [
  liveBus(
    'LX1',
    at: _busAt,
    recordedAt: now,
    direction: null,
    flags: const [LiveVehicleFlag.offRoute],
  ),
]);

void main() {
  late FakeClient client;
  late FakeClock clock;
  late MapController controller;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    client.network.addStop(
      'near',
      'Charing Cross',
      lat: 51.5080,
      lon: -0.1270,
      letter: 'F',
    );
  });

  /// Nearby at zoom 14, with a bus and a stop drawn in full.
  Future<void> start(WidgetTester tester) async {
    await pumpApp(tester, client: client, clock: clock);
    controller = mapController(tester);
    controller.move(_centre, 14);
    client.live.latest.send(_snapshot(clock.now));
    await advance(tester, clock, const Duration(seconds: 1), step: _frame);
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(_busOpacity(tester), 1);
    expect(_stopOpacity(tester), 1);
  }

  testWidgets('zooming Nearby out past 13.5 fades the buses and stops out '
      'as they were, then asks for no more frames', (tester) async {
    await start(tester);

    controller.move(_centre, 13.4);
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 130),
      step: _frame,
    );
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(_busOpacity(tester), inExclusiveRange(0, 1));
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsOneWidget);
    expect(_stopOpacity(tester), inExclusiveRange(0, 1));

    await advance(
      tester,
      clock,
      const Duration(milliseconds: 170),
      step: _frame,
    );
    expect(busLayer(tester).debugDrawnCount, 0);
    expect(_busOpacity(tester), 0);
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('zooming back in mid-fade fades them back in from where they '
      'were, and zooming in from hidden fades them in the same way', (
    tester,
  ) async {
    await start(tester);

    controller.move(_centre, 13.4);
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 130),
      step: _frame,
    );
    final busFaded = _busOpacity(tester);
    final stopFaded = _stopOpacity(tester);
    expect(busFaded, inExclusiveRange(0, 1));
    expect(stopFaded, inExclusiveRange(0, 1));

    // Within a frame's step of where they were, either way: no pop.
    controller.move(_centre, 14);
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 16),
      step: _frame,
    );
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(_busOpacity(tester), closeTo(busFaded, 0.1));
    expect(_stopOpacity(tester), closeTo(stopFaded, 0.1));

    await advance(
      tester,
      clock,
      const Duration(milliseconds: 100),
      step: _frame,
    );
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(_busOpacity(tester), inExclusiveRange(busFaded, 1));
    expect(_stopOpacity(tester), inExclusiveRange(stopFaded, 1));

    await advance(
      tester,
      clock,
      const Duration(milliseconds: 200),
      step: _frame,
    );
    expect(busLayer(tester).debugDrawnCount, 1);
    expect(_busOpacity(tester), 1);
    expect(_stopOpacity(tester), 1);

    // The stream's snapshot takes over from the buses held.
    client.live.latest.send(_snapshot(clock.now));
    await advance(tester, clock, const Duration(seconds: 1), step: _frame);
    expect(busLayer(tester).debugDrawnCount, 1);

    controller.move(_centre, 13.4);
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 400),
      step: _frame,
    );
    expect(find.byKey(StopLayer.plainKeyFor('near')), findsNothing);

    controller.move(_centre, 14);
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 130),
      step: _frame,
    );
    expect(_busOpacity(tester), inExclusiveRange(0, 1));
    expect(_stopOpacity(tester), inExclusiveRange(0, 1));
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 200),
      step: _frame,
    );
    expect(_busOpacity(tester), 1);
    expect(_stopOpacity(tester), 1);
  });
}
