import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

const _angel = '490000007F';

/// Where the bus's GPS puts it: near Angel Station.
const _busAt = LatLng(51.5330, -0.1050);

double _top(WidgetTester tester, String naptanId) =>
    tester.getTopLeft(find.byKey(BusSheet.callKey(naptanId))).dy;

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    client.network.addStop(
      _angel,
      'Angel Station',
      lat: 51.5320,
      lon: -0.1060,
      letter: 'F',
    );
  });

  /// Starts the app, opens Angel Station and then [plate] from it, and
  /// drags the sheet up to show all of it.
  Future<void> openBus(
    WidgetTester tester,
    String plate, {
    String? from,
  }) async {
    await pumpApp(tester, client: client, clock: clock);
    if (from != null) focusService().push(StopFocus(from));
    await openSheet(tester, BusFocus(plate, fromStop: from));
  }

  testWidgets('opened from a stop, a bus shows where it is going, how fresh '
      'its GPS is, when it is due at the stop, the stops ahead, and the next '
      'bus on its line', (tester) async {
    final now = clock.now;
    client.arrivals.journeys['LTZ1001'] = busJourney(
      now,
      vehicle: liveBus(
        'LTZ1001',
        at: _busAt,
        recordedAt: now.subtract(const Duration(seconds: 14)),
        destination: 'Oxford Circus',
      ),
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
        upcomingCall(_angel, 'Angel Station', now, const Duration(minutes: 4)),
        upcomingCall(
          'penton',
          'Pentonville Road',
          now,
          const Duration(minutes: 7),
        ),
      ],
    );
    client.arrivals.stops[_angel] = [
      arrival('LTZ1001', now, due: const Duration(minutes: 4)),
      arrival('LTZ5005', now, due: const Duration(minutes: 7), lineId: '38'),
      arrival('LTZ2002', now, due: const Duration(minutes: 10)),
    ];
    await openBus(tester, 'LTZ1001', from: _angel);

    expect(find.byType(BusSheet), findsOneWidget);
    expect(find.text('to Oxford Circus'), findsOneWidget);
    expect(find.text('Bus LTZ1001'), findsOneWidget);
    expect(find.text('GPS 14 s ago'), findsOneWidget);
    expect(find.text('To your stop · Angel Station F'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(BusSheet.toYourStopKey),
        matching: find.text('3–6 min'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Ends at'), findsNothing);

    expect(_top(tester, 'upper'), lessThan(_top(tester, _angel)));
    expect(_top(tester, _angel), lessThan(_top(tester, 'penton')));
    expect(
      find.descendant(
        of: find.byKey(BusSheet.callKey('penton')),
        matching: find.text('6–9 min'),
      ),
      findsOneWidget,
    );

    // The map follows this bus.
    expect(
      tester.widget<BusLayer>(find.byType(BusLayer)).selectedId,
      'LTZ1001',
    );
    expect(client.live.latest.subscriptions.last.focusedPlate, 'LTZ1001');

    await tester.tap(find.text('Next 73 · 6 min behind'));
    await tester.pump();
    expect(currentFocus(), const BusFocus('LTZ2002', fromStop: _angel));
    expect(focusService().stack, hasLength(3));
  });

  testWidgets('a bus with no live GPS whose trip ends early says so, and '
      'its journey is asked for again every 30 s', (tester) async {
    final now = clock.now;
    client.arrivals.journeys['LTZ3003'] = busJourney(
      now,
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
        upcomingCall(
          'green',
          'Islington Green',
          now,
          const Duration(minutes: 5),
        ),
      ],
      endsAt: 'Islington Green',
    );
    await openBus(tester, 'LTZ3003');

    expect(find.text('No live GPS'), findsOneWidget);
    expect(find.text('Ends at Islington Green'), findsOneWidget);
    expect(find.textContaining('To your stop'), findsNothing);
    expect(find.textContaining('min behind'), findsNothing);
    expect(client.arrivals.busRequests, ['LTZ3003']);

    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(client.arrivals.busRequests, ['LTZ3003', 'LTZ3003']);
  });

  testWidgets('a bus whose times cannot be had says so, and shows its stops '
      'ahead once they come', (tester) async {
    const unavailable = 'This bus’s times aren’t available right now.';
    client.arrivals.journeys['LTZ8008'] = busJourney(
      clock.now,
      calls: [
        upcomingCall(
          'upper',
          'Upper Street',
          clock.now,
          const Duration(minutes: 2),
        ),
      ],
    );
    client.arrivals.error = ArrivalsUnavailableException(message: 'TfL down');
    await openBus(tester, 'LTZ8008');
    expect(find.text(unavailable), findsOneWidget);

    client.arrivals.error = null;
    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(find.text(unavailable), findsNothing);
    expect(find.text('Upper Street'), findsOneWidget);
  });

  /// Sends a delta carrying [vehicle] on the live stream.
  Future<void> sendFix(WidgetTester tester, LiveVehicle vehicle) async {
    client.live.latest.send(delta(clock.now, vehicles: [vehicle]));
    // The fake stream delivers after the first frame's build; the second
    // shows it.
    await tester.pump();
    await tester.pump();
  }

  testWidgets('a new fix on the live stream starts the GPS age again at '
      'once, without waiting for the next poll', (tester) async {
    final now = clock.now;
    client.arrivals.journeys['LTZ6006'] = busJourney(
      now,
      vehicle: liveBus(
        'LTZ6006',
        at: _busAt,
        recordedAt: now.subtract(const Duration(seconds: 60)),
      ),
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
      ],
    );
    await openBus(tester, 'LTZ6006');
    expect(find.text('GPS 60 s ago'), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 3), step: second);
    expect(find.text('GPS 63 s ago'), findsOneWidget);
    await sendFix(
      tester,
      liveBus('LTZ6006', at: _busAt, recordedAt: clock.now),
    );
    expect(find.text('GPS 0 s ago'), findsOneWidget);
    await advance(tester, clock, const Duration(seconds: 2), step: second);
    expect(find.text('GPS 2 s ago'), findsOneWidget);
  });

  testWidgets('a new fix asks for the stops ahead again at once, but not '
      'again within 10 s', (tester) async {
    final now = clock.now;
    client.arrivals.journeys['LTZ7007'] = busJourney(
      now,
      vehicle: liveBus(
        'LTZ7007',
        at: _busAt,
        recordedAt: now.subtract(const Duration(seconds: 20)),
      ),
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
      ],
    );
    await openBus(tester, 'LTZ7007');
    expect(client.arrivals.busRequests, ['LTZ7007']);

    await advance(tester, clock, const Duration(seconds: 11), step: second);
    await sendFix(
      tester,
      liveBus('LTZ7007', at: _busAt, recordedAt: clock.now),
    );
    expect(client.arrivals.busRequests, ['LTZ7007', 'LTZ7007']);

    await advance(tester, clock, const Duration(seconds: 5), step: second);
    await sendFix(
      tester,
      liveBus('LTZ7007', at: _busAt, recordedAt: clock.now),
    );
    expect(client.arrivals.busRequests, ['LTZ7007', 'LTZ7007']);
  });

  testWidgets('a bus whose GPS goes stale says its position is estimated, '
      'as the map fades it', (tester) async {
    // Long enough on one stream to need the server's heartbeats.
    client.live.heartbeat = true;
    final now = clock.now;
    client.arrivals.journeys['LTZ4004'] = busJourney(
      now,
      vehicle: liveBus(
        'LTZ4004',
        at: _busAt,
        recordedAt: now.subtract(const Duration(seconds: 80)),
      ),
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
      ],
    );
    await openBus(tester, 'LTZ4004');
    expect(find.text('GPS 80 s ago'), findsOneWidget);
    expect(find.textContaining('position estimated'), findsNothing);
    expect(find.byIcon(Icons.location_off), findsNothing);

    await advance(tester, clock, const Duration(seconds: 15), step: second);
    expect(find.text('GPS 1 min ago'), findsOneWidget);
    expect(find.text('No GPS for 1 min · position estimated'), findsOneWidget);
    // Tagged as the map tags a stale bus.
    expect(find.byIcon(Icons.location_off), findsOneWidget);
  });
}
