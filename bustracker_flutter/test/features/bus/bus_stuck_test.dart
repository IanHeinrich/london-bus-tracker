import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_ahead/camera_ahead_row.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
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

/// A camera 100 m behind the bus, and one 600 m ahead of it.
const _behind = oxfordCamera;
const _ahead = angelCamera;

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
      RouteCamera(cameraId: _behind, s: 900, offsetMetres: 6),
      RouteCamera(cameraId: _ahead, s: 1600, offsetMetres: 4),
    ];
    images.stills[_behind] = const StillTaken(Duration(minutes: 3));
    images.stills[_ahead] = const StillTaken(Duration(minutes: 1));
  });

  LiveVehicle bus({DateTime? stuckSince}) => liveBus(
    _plate,
    at: const LatLng(51.5070, -0.1290),
    recordedAt: clock.now,
    s: 1000,
    destination: 'Oxford Circus',
    stuckSince: stuckSince,
  );

  /// Pumps 3 s of frames: the followed bus never lets the map settle.
  Future<void> run(WidgetTester tester) => advance(
    tester,
    clock,
    const Duration(seconds: 3),
  );

  /// Opens the bus [plate]'s sheet, journey stopping next at [calls], then
  /// sends it [vehicle] on the live stream and drags the sheet up.
  Future<void> openBus(
    WidgetTester tester,
    LiveVehicle vehicle, {
    List<String> calls = const ['Upper Street'],
  }) async {
    final now = clock.now;
    client.arrivals.journeys[_plate] = busJourney(
      now,
      vehicle: vehicle,
      calls: [
        for (final (i, name) in calls.indexed)
          upcomingCall('stop$i', name, now, Duration(minutes: 2 + i)),
      ],
    );
    await pumpApp(tester, client: client, clock: clock, cameraImages: images);
    focusService().push(const BusFocus(_plate));
    await tester.pump();
    await tester.pump();
    client.live.latest.send(snapshot(clock.now, [vehicle]));
    await run(tester);
    await tester.drag(find.text('Bus $_plate'), const Offset(0, -300));
    await run(tester);
  }

  /// Sends the bus again as the server would, flagged stuck since
  /// [stuckSince] or, without it, not.
  Future<void> send(WidgetTester tester, {DateTime? stuckSince}) async {
    client.live.latest.send(
      delta(clock.now, vehicles: [bus(stuckSince: stuckSince)]),
    );
    await run(tester);
  }

  testWidgets('a stuck bus says how long, near the next stop, counting up '
      'by the second', (tester) async {
    final since = clock.now.subtract(const Duration(minutes: 4));
    await openBus(tester, bus(stuckSince: since));

    expect(find.byKey(BusSheet.stuckKey), findsOneWidget);
    expect(find.text('Stuck for 4 min near Upper Street'), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 40), step: second);
    expect(find.text('Stuck for 4 min near Upper Street'), findsOneWidget);
    await advance(tester, clock, const Duration(seconds: 25), step: second);
    expect(find.text('Stuck for 5 min near Upper Street'), findsOneWidget);
  });

  testWidgets('with no stop ahead known it just says how long', (
    tester,
  ) async {
    final since = clock.now.subtract(const Duration(minutes: 4));
    await openBus(tester, bus(stuckSince: since), calls: const []);

    expect(find.text('Stuck for 4 min'), findsOneWidget);
    expect(find.textContaining('near'), findsNothing);
  });

  testWidgets('the Camera ahead card is the compact one while moving, '
      'and while stuck an expanded one for the nearest camera within '
      '150 m behind or 400 m ahead; clearing the flag restores it', (
    tester,
  ) async {
    await openBus(tester, bus());

    expect(find.byKey(BusSheet.stuckKey), findsNothing);
    final compact = find.byKey(CameraAheadRow.rowKey);
    final expanded = find.byKey(CameraAheadRow.expandedKey);
    expect(compact, findsOneWidget);
    expect(expanded, findsNothing);
    // Moving, the camera 100 m behind is passed and the one 600 m ahead is
    // within 1.5 km.
    expect(find.text('Camera ahead · 600 m'), findsOneWidget);
    expect(find.text('Angel / Upper St'), findsOneWidget);
    expect(find.text('Oxford St / Orchard St'), findsNothing);

    await send(
      tester,
      stuckSince: clock.now.subtract(const Duration(minutes: 2)),
    );

    expect(compact, findsNothing);
    expect(expanded, findsOneWidget);
    // Stuck, the one 600 m ahead is out of reach and the one behind counts.
    expect(find.text('Camera 100 m behind'), findsOneWidget);
    expect(find.text('Oxford St / Orchard St'), findsOneWidget);
    expect(find.text('Angel / Upper St'), findsNothing);
    expect(
      find.descendant(of: expanded, matching: find.text('3 min ago')),
      findsOneWidget,
    );

    await send(tester);

    expect(find.byKey(BusSheet.stuckKey), findsNothing);
    expect(expanded, findsNothing);
    expect(compact, findsOneWidget);
    expect(find.text('Camera ahead · 600 m'), findsOneWidget);
  });

  testWidgets('a stuck bus whose GPS then goes silent past 90 s is no '
      'longer said to be stuck, and its card is the compact one', (
    tester,
  ) async {
    final since = clock.now.subtract(const Duration(minutes: 4));
    await openBus(tester, bus(stuckSince: since));
    expect(find.byKey(BusSheet.stuckKey), findsOneWidget);
    expect(find.byKey(CameraAheadRow.expandedKey), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 70), step: second);
    expect(find.textContaining('No GPS for'), findsNothing);
    expect(find.byKey(BusSheet.stuckKey), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(find.textContaining('No GPS for'), findsOneWidget);
    expect(find.byKey(BusSheet.stuckKey), findsNothing);
    expect(find.textContaining('Stuck'), findsNothing);
    expect(find.byKey(CameraAheadRow.expandedKey), findsNothing);
    expect(find.byKey(CameraAheadRow.rowKey), findsOneWidget);
  });

  testWidgets('a stuck bus whose nearest camera is ahead of it says how '
      'far ahead', (tester) async {
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: _behind, s: 800, offsetMetres: 6),
      RouteCamera(cameraId: _ahead, s: 1080, offsetMetres: 4),
    ];
    final since = clock.now.subtract(const Duration(minutes: 2));
    await openBus(tester, bus(stuckSince: since));

    // 200 m behind is out of reach.
    expect(find.byKey(CameraAheadRow.expandedKey), findsOneWidget);
    expect(find.text('Camera 80 m ahead'), findsOneWidget);
    expect(find.text('Angel / Upper St'), findsOneWidget);
  });

  testWidgets('tapping the expanded card opens the camera on the bus\'s '
      'line', (tester) async {
    final since = clock.now.subtract(const Duration(minutes: 2));
    await openBus(tester, bus(stuckSince: since));

    await tester.tap(find.byKey(CameraAheadRow.expandedKey));
    await run(tester);

    expect(
      currentFocus(),
      const CameraFocus(_behind, from: BusFocus(_plate)),
    );
  });
}
