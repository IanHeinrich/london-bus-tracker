import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_ahead/camera_ahead_row.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_camera_images.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/two_cameras.dart';

const _plate = 'LTZ1001';

LiveVehicle _bus() => liveBus(
  _plate,
  at: const LatLng(51.5070, -0.1290),
  recordedAt: DateTime.utc(2026, 12, 6, 12),
  s: 1000,
  destination: 'Oxford Circus',
);

void main() {
  late FakeClient client;
  late FakeClock clock;
  late FakeCameraImages images;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    images = FakeCameraImages();
    addTwoCameras(client.cameras);
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: oxfordCamera, s: 1400, offsetMetres: 6),
      RouteCamera(cameraId: angelCamera, s: 2200, offsetMetres: 4),
    ];
    final now = clock.now;
    client.arrivals.journeys[_plate] = busJourney(
      now,
      vehicle: _bus(),
      calls: [
        upcomingCall('upper', 'Upper Street', now, const Duration(minutes: 2)),
      ],
    );
  });

  Future<void> start(WidgetTester tester) => pumpApp(
    tester,
    client: client,
    clock: clock,
    cameraImages: images,
  );

  /// Pumps 3 s of frames: the followed bus never lets the map settle.
  Future<void> run(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Drags the camera's sheet up to show all of it.
  Future<void> expand(WidgetTester tester) async {
    await tester.drag(find.byType(CameraStill), const Offset(0, -300));
    await run(tester);
  }

  Future<void> openBus(WidgetTester tester) async {
    await start(tester);
    focusService().push(const BusFocus(_plate));
    await tester.pump();
    await tester.pump();
    client.live.latest.send(snapshot(clock.now, [_bus()]));
    await run(tester);
  }

  testWidgets('the Bus sheet shows the working camera ahead; tapping it '
      'opens the camera on the bus\'s line, and back returns to the bus', (
    tester,
  ) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    images.stills[angelCamera] = const StillTaken(Duration(minutes: 1));
    await openBus(tester);

    final row = find.byKey(CameraAheadRow.rowKey);
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('Camera ahead · 400 m')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Oxford St / Orchard St')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('3 min ago')),
      findsOneWidget,
    );
    // The map shows the cameras ahead of the bus.
    expect(cameraMarker(oxfordCamera), findsOneWidget);
    expect(cameraMarker(angelCamera), findsOneWidget);

    await tester.tap(row);
    await run(tester);

    expect(
      currentFocus(),
      const CameraFocus(oxfordCamera, from: BusFocus(_plate)),
    );
    await expand(tester);
    expect(find.text('On the 73 · 400 m ahead of the bus'), findsOneWidget);
    // The map shows the bus's line faintly and the bus itself.
    final lines = tester
        .widget<RouteLineLayer>(find.byType(RouteLineLayer))
        .lines;
    expect(lines, hasLength(1));
    expect(lines.single.lineId, '73');
    expect(lines.single.direction, RouteDirection.outbound);
    expect(lines.single.weight, RouteLineWeight.faint);
    expect(tester.widget<BusLayer>(find.byType(BusLayer)).selectedId, _plate);

    await tester.tap(find.byTooltip('Back'));
    await run(tester);
    expect(currentFocus(), const BusFocus(_plate));
    expect(find.byType(BusSheet), findsOneWidget);
  });

  testWidgets('a camera the bus has passed is no longer ahead: the row and '
      'the map measure from where the bus is drawn, not its last fix', (
    tester,
  ) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    images.stills[angelCamera] = const StillTaken(Duration(minutes: 1));
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: oxfordCamera, s: 1150, offsetMetres: 6),
      RouteCamera(cameraId: angelCamera, s: 1800, offsetMetres: 4),
    ];
    // Due north for 3 km, 1 km along it at the cameras.
    client.network.addRoute('73', const [
      LatLng(51.4990, -0.1270),
      LatLng(51.5260, -0.1270),
    ]);
    await start(tester);
    focusService().push(const BusFocus(_plate));
    await tester.pump();
    await tester.pump();
    client.live.latest.send(
      snapshot(clock.now, [
        liveBus(
          _plate,
          at: const LatLng(51.5080, -0.1270),
          recordedAt: clock.now,
          s: 1000,
          v: 10,
          destination: 'Oxford Circus',
        ),
      ]),
    );
    await run(tester);

    final row = find.byKey(CameraAheadRow.rowKey);
    expect(
      find.descendant(of: row, matching: find.text('Camera ahead · 150 m')),
      findsOneWidget,
    );
    expect(cameraMarker(oxfordCamera), findsOneWidget);
    expect(cameraMarker(angelCamera), findsOneWidget);

    // No message comes, but the drawn bus runs on to 1250 m, 100 m past
    // the first camera.
    await advance(tester, clock, const Duration(seconds: 25));

    expect(
      find.descendant(of: row, matching: find.text('Camera ahead · 550 m')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.text('Angel / Upper St')),
      findsOneWidget,
    );
    expect(cameraMarker(oxfordCamera), findsNothing);
    expect(cameraMarker(angelCamera), findsOneWidget);

    // The camera's sheet counts down as the drawn bus closes in.
    focusService().push(const CameraFocus(angelCamera, from: BusFocus(_plate)));
    await run(tester);
    await expand(tester);
    expect(find.text('On the 73 · 550 m ahead of the bus'), findsOneWidget);
    await advance(tester, clock, const Duration(seconds: 10));
    expect(find.text('On the 73 · 450 m ahead of the bus'), findsOneWidget);

    // A camera the drawn bus has passed is on its line, not ahead of it.
    focusService().replace(
      const CameraFocus(oxfordCamera, from: BusFocus(_plate)),
    );
    await run(tester);
    await expand(tester);
    expect(find.text('On the 73'), findsOneWidget);
  });

  testWidgets('a camera the server holds off is not skipped: its row '
      'holds its place, loading, until the wait is over', (tester) async {
    images.stills[oxfordCamera] = const StillBusy(20);
    images.stills[angelCamera] = const StillTaken(Duration(minutes: 1));
    await openBus(tester);

    final row = find.byKey(CameraAheadRow.rowKey);
    expect(row, findsOneWidget);
    expect(find.text('Camera ahead · 400 m'), findsOneWidget);
    expect(find.text('Angel / Upper St'), findsNothing);
    expect(
      find.descendant(of: row, matching: find.textContaining('min ago')),
      findsNothing,
    );
    // Above the stops ahead, so a long route does not push it away.
    expect(
      tester.getTopLeft(row).dy,
      lessThan(tester.getTopLeft(find.text('Stops ahead')).dy),
    );

    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 2));
    await advance(tester, clock, const Duration(seconds: 25), step: second);
    await run(tester);

    expect(find.text('Camera ahead · 400 m'), findsOneWidget);
    expect(find.text('Oxford St / Orchard St'), findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('2 min ago')),
      findsOneWidget,
    );
  });

  for (final (name, angelS, shown) in [
    (
      'a camera turned away is skipped for the next one ahead',
      1900.0,
      findsOneWidget,
    ),
    (
      'with no working camera within 1.5 km ahead there is no row',
      2600.0,
      findsNothing,
    ),
  ]) {
    testWidgets(name, (tester) async {
      images.stills[oxfordCamera] = const StillTurnedAway();
      images.stills[angelCamera] = const StillTaken(Duration(minutes: 1));
      client.cameras.routes[('73', RouteDirection.outbound)] = [
        RouteCamera(cameraId: oxfordCamera, s: 1400, offsetMetres: 6),
        RouteCamera(cameraId: angelCamera, s: angelS, offsetMetres: 4),
      ];
      await openBus(tester);

      expect(find.byType(BusSheet), findsOneWidget);
      expect(find.byKey(CameraAheadRow.rowKey), shown);
      expect(find.text('Camera ahead · 900 m'), shown);
      expect(find.text('Angel / Upper St'), shown);
    });
  }

  testWidgets('the Bus sheet asks again for a line\'s cameras that failed to '
      'load, and then shows the camera ahead', (tester) async {
    client.live.heartbeat = true;
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    await start(tester);
    client.cameras.error = Exception('down');
    focusService().push(const BusFocus(_plate));
    await tester.pump();
    client.live.latest.send(snapshot(clock.now, [_bus()]));
    await advance(tester, clock, second);
    expect(client.cameras.routeRequests, hasLength(1));
    expect(find.byKey(CameraAheadRow.rowKey), findsNothing);

    client.cameras.error = null;
    await advance(
      tester,
      clock,
      TrafficCameraService.retryDelay,
      step: second,
    );
    expect(client.cameras.routeRequests, hasLength(2));
    expect(find.byKey(CameraAheadRow.rowKey), findsOneWidget);
  });

  /// Sends the bus again on the live stream, as each message does.
  void sendBus() =>
      client.live.latest.send(delta(clock.now, vehicles: [_bus()]));

  testWidgets('a camera opened from a bus whose line has no cameras along '
      'it says only which line it is on, asking for them once', (
    tester,
  ) async {
    client.cameras.routes.clear();
    await openBus(tester);
    focusService().push(
      const CameraFocus(oxfordCamera, from: BusFocus(_plate)),
    );
    await run(tester);
    for (var i = 0; i < 5; i++) {
      sendBus();
      await run(tester);
    }

    await expand(tester);
    expect(find.text('On the 73'), findsOneWidget);
    expect(client.cameras.routeRequests, [('73', RouteDirection.outbound)]);
  });

  // Time passes on the clock as on the frames here: a failed ask may be
  // repeated after a wait on the clock, and the sheet waits on frames.
  testWidgets('a camera opened from a bus whose line\'s cameras failed to '
      'load asks for them again once the service may, and then says how '
      'far ahead of the bus it is', (tester) async {
    const step = Duration(seconds: 2);
    await start(tester);
    client.cameras.error = Exception('down');
    focusService().push(const BusFocus(_plate));
    await tester.pump();
    await tester.pump();
    sendBus();
    await advance(tester, clock, step, step: second);
    expect(client.cameras.routeRequests, hasLength(1));

    client.cameras.error = null;
    focusService().push(
      const CameraFocus(oxfordCamera, from: BusFocus(_plate)),
    );
    await advance(tester, clock, step, step: second);
    await tester.drag(find.byType(CameraStill), const Offset(0, -300));
    await advance(tester, clock, step, step: second);
    expect(find.text('On the 73'), findsOneWidget);

    for (var i = 0; i < 5; i++) {
      sendBus();
      await advance(tester, clock, step, step: second);
    }
    expect(client.cameras.routeRequests, hasLength(1));

    await advance(
      tester,
      clock,
      TrafficCameraService.retryDelay,
      step: second,
    );
    expect(client.cameras.routeRequests, hasLength(2));
    expect(find.text('On the 73 · 400 m ahead of the bus'), findsOneWidget);
  });
}
