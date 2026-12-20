import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/device_favourites.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
  });

  /// Starts the app with route 73 a favourite, its chip on Nearby.
  Future<void> startWithRoute73(WidgetTester tester) async {
    client.network.addLine('73');
    final favourites = DeviceFavourites(client.network)
      ..addRoute('73', direction: RouteDirection.outbound);
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      preferences: favourites.preferences,
    );
  }

  testWidgets('on Nearby night routes are indigo and ends-early buses '
      'tagged; on a route only its buses show, in its colour, the other '
      'direction outlined', (tester) async {
    await startWithRoute73(tester);
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        liveBus(
          'OUT',
          at: const LatLng(51.5080, -0.1270),
          recordedAt: now,
          direction: RouteDirection.outbound,
        ),
        liveBus(
          'IN',
          at: const LatLng(51.5060, -0.1290),
          recordedAt: now,
          direction: RouteDirection.inbound,
        ),
        liveBus(
          'OTHER',
          at: const LatLng(51.5090, -0.1250),
          recordedAt: now,
          lineId: '30',
          flags: const [LiveVehicleFlag.endsEarly],
        ),
        liveBus(
          'NIGHT',
          at: const LatLng(51.5070, -0.1260),
          recordedAt: now,
          lineId: 'n73',
        ),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    Iterable<(String, BusVariant, bool, Color?)> badges() => busLayer(tester)
        .debugSpriteKeys
        .map((key) => (key.label, key.variant, key.endsEarly, key.fill));

    expect(badges(), contains(('30', BusVariant.live, true, null)));
    expect(badges(), contains(('73', BusVariant.live, false, null)));
    expect(badges(), contains(('N73', BusVariant.night, false, null)));

    await tester.tap(find.text('Route 73'));
    await advance(tester, clock, const Duration(milliseconds: 500));

    expect(currentFocus(), const RouteFocus('73', RouteDirection.outbound));
    final colour = LineColours.ofLine('73');
    expect(badges(), contains(('73', BusVariant.route, false, colour)));
    expect(badges(), contains(('73', BusVariant.routeAlt, false, colour)));
    expect(busLayer(tester).debugPositionOf('OTHER'), isNull);
    expect(busLayer(tester).debugPositionOf('NIGHT'), isNull);
    expect(busLayer(tester).debugPositionOf('OUT'), isNotNull);
  });

  testWidgets('a bus whose GPS is stale is drawn faded with a no-location '
      'tag, a fresh one without; while the stream is down every bus is', (
    tester,
  ) async {
    await pumpApp(tester, client: client, clock: clock);
    final now = clock.now;
    client.live.latest.send(
      snapshot(now, [
        liveBus('FRESH', at: const LatLng(51.5080, -0.1270), recordedAt: now),
        liveBus(
          'OLD',
          at: const LatLng(51.5060, -0.1290),
          recordedAt: now.subtract(const Duration(minutes: 3)),
          lineId: '38',
          flags: const [LiveVehicleFlag.stale],
        ),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    Iterable<(String, bool)> badges() =>
        busLayer(tester).debugSpriteKeys.map((key) => (key.label, key.stale));
    expect(badges(), contains(('38', true)));
    expect(badges(), isNot(contains(('38', false))));
    expect(badges(), contains(('73', false)));
    expect(busVariants(tester), {
      'FRESH': BusVariant.live,
      'OLD': BusVariant.stale,
    });

    client.live.latest.fail(const WebSocketClosedException());
    await advance(tester, clock, const Duration(milliseconds: 200));
    expect(busVariants(tester), {
      'FRESH': BusVariant.stale,
      'OLD': BusVariant.stale,
    });
    expect(badges(), contains(('73', true)));
  });

  testWidgets('a stuck bus is drawn amber on Nearby and on a route, whichever '
      'way it runs, keeping its ends-early tag; a stale one stays stale', (
    tester,
  ) async {
    await startWithRoute73(tester);
    final now = clock.now;
    final since = now.subtract(const Duration(minutes: 5));
    client.live.latest.send(
      snapshot(now, [
        liveBus('MOVING', at: const LatLng(51.5080, -0.1270), recordedAt: now),
        liveBus(
          'STUCK',
          at: const LatLng(51.5060, -0.1290),
          recordedAt: now,
          stuckSince: since,
        ),
        liveBus(
          'STUCKEND',
          at: const LatLng(51.5090, -0.1250),
          recordedAt: now,
          stuckSince: since,
          flags: const [LiveVehicleFlag.endsEarly],
        ),
        liveBus(
          'STUCKBACK',
          at: const LatLng(51.5070, -0.1260),
          recordedAt: now,
          direction: RouteDirection.inbound,
          stuckSince: since,
        ),
        liveBus(
          'OLD',
          at: const LatLng(51.5050, -0.1300),
          recordedAt: now.subtract(const Duration(minutes: 3)),
          stuckSince: since,
          flags: const [LiveVehicleFlag.stale],
        ),
        liveBus(
          'NIGHT',
          at: const LatLng(51.5040, -0.1310),
          recordedAt: now,
          lineId: 'n73',
          stuckSince: since,
        ),
      ]),
    );
    await advance(tester, clock, const Duration(seconds: 1));

    expect(busVariants(tester), {
      'MOVING': BusVariant.live,
      'STUCK': BusVariant.stuck,
      'STUCKEND': BusVariant.stuck,
      'STUCKBACK': BusVariant.stuck,
      'OLD': BusVariant.stale,
      'NIGHT': BusVariant.stuck,
    });
    expect(busMarkers(tester)['STUCKEND']!.endsEarly, isTrue);
    expect(busMarkers(tester)['STUCK']!.endsEarly, isFalse);

    await tester.tap(find.text('Route 73'));
    await advance(tester, clock, const Duration(milliseconds: 500));

    expect(currentFocus(), const RouteFocus('73', RouteDirection.outbound));
    expect(busVariants(tester), {
      'MOVING': BusVariant.route,
      'STUCK': BusVariant.stuck,
      'STUCKEND': BusVariant.stuck,
      'STUCKBACK': BusVariant.stuck,
      'OLD': BusVariant.stale,
    });
    expect(busMarkers(tester)['STUCKEND']!.endsEarly, isTrue);

    // The flag clears with the bus's next message.
    client.live.latest.send(
      delta(
        now,
        vehicles: [
          liveBus(
            'STUCK',
            at: const LatLng(51.5060, -0.1290),
            recordedAt: now,
          ),
        ],
      ),
    );
    await advance(tester, clock, const Duration(seconds: 1));
    expect(busVariants(tester)['STUCK'], BusVariant.route);
  });

  testWidgets('a bus found again after two minutes without a fix pulses, '
      'and the pulse is gone within a second', (tester) async {
    // Long enough on one stream to need the server's heartbeats.
    client.live.heartbeat = true;
    await pumpApp(tester, client: client, clock: clock);
    final stream = client.live.latest;
    LiveVehicle fix(DateTime recordedAt) => liveBus(
      'LX1',
      at: const LatLng(51.5090, -0.1290),
      recordedAt: recordedAt,
      direction: null,
      flags: const [LiveVehicleFlag.offRoute],
    );
    // A frame's step at about 60 a second, fine enough to see a pulse.
    const frame = Duration(milliseconds: 16);

    final first = clock.now;
    stream.send(snapshot(first, [fix(first)]));
    await advance(tester, clock, const Duration(seconds: 1), step: frame);
    expect(busLayer(tester).debugPositionOf('LX1'), isNotNull);
    expect(busLayer(tester).debugPulseOf('LX1'), isNull);

    await advance(
      tester,
      clock,
      const Duration(seconds: 119),
      step: second,
    );
    expect(busLayer(tester).debugPulseOf('LX1'), isNull);

    final found = clock.now;
    stream.send(delta(found, vehicles: [fix(found)]));
    await advance(
      tester,
      clock,
      const Duration(milliseconds: 100),
      step: frame,
    );
    final early = busLayer(tester).debugPulseOf('LX1');
    expect(early, isNotNull);
    expect(early, inInclusiveRange(0, 0.5));

    await advance(
      tester,
      clock,
      const Duration(milliseconds: 300),
      step: frame,
    );
    expect(busLayer(tester).debugPulseOf('LX1'), greaterThan(early!));

    await advance(
      tester,
      clock,
      const Duration(milliseconds: 600),
      step: frame,
    );
    expect(busLayer(tester).debugPulseOf('LX1'), isNull);
    expect(busLayer(tester).debugPositionOf('LX1'), isNotNull);
  });
}
