import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_layer/camera_layer.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_sheet/camera_sheet.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_still/camera_still.dart';
import 'package:bustracker_flutter/features/map/widgets/map_hover/map_hover_card.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_camera_images.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clip_player.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/two_cameras.dart';

Finder _dot(String cameraId) =>
    find.byKey(TrafficCameraLayer.dotKeyFor(cameraId));

/// [finder] inside the camera's frame.
Finder _inFrame(Finder finder) =>
    find.descendant(of: find.byType(CameraStill), matching: finder);

void main() {
  late FakeClient client;
  late FakeClock clock;
  late FakeCameraImages images;
  late FakeClipPlayer clips;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    images = FakeCameraImages();
    clips = FakeClipPlayer();
    addTwoCameras(client.cameras);
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(400, 800),
    Map<String, Object>? preferences,
    LatLng rider = const LatLng(51.5074, -0.1278),
  }) async {
    // The rider's fix brings the map to street zoom, where Nearby shows
    // cameras.
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      location: FakeLocation(position: rider),
      cameraImages: images,
      clips: clips,
      size: size,
      preferences: preferences,
    );
  }

  /// Drags the sheet up to show all of it.
  Future<void> expand(WidgetTester tester) async {
    await tester.drag(find.byType(CameraStill), const Offset(0, -300));
    await settle(tester);
  }

  testWidgets('on a phone a camera opened from Nearby is centred in the map '
      'above the camera sheet, not above the shorter sheet it replaced', (
    tester,
  ) async {
    const size = Size(400, 800);
    await start(tester, size: size);

    await tester.tap(cameraMarker(oxfordCamera));
    await settle(tester);

    expect(currentFocus(), const CameraFocus(oxfordCamera));
    final clearHeight = size.height * (1 - CameraSheet.openFraction(size));
    final at = screenOf(tester, oxfordCameraAt);
    expect(at.dx, closeTo(size.width / 2, 1));
    expect(at.dy, closeTo(clearHeight / 2, 1));
  });

  testWidgets('a camera marker opens its sheet: the tidied name, which way '
      'it faces, its still with its age by the server\'s clock, what else '
      'its view says and where the images come from', (tester) async {
    // The phone's own clock is an hour out; the age must not use it.
    clock.deviceOffset = const Duration(hours: 1);
    images.stills[oxfordCamera] = const StillTaken(
      Duration(minutes: 3, seconds: 30),
    );
    await start(tester);

    expect(cameraMarker(oxfordCamera), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        'Traffic camera, Oxford St / Orchard St, faces east',
      ),
      findsOneWidget,
    );
    await tester.tap(cameraMarker(oxfordCamera));
    await settle(tester);

    expect(currentFocus(), const CameraFocus(oxfordCamera));
    expect(find.byType(CameraSheet), findsOneWidget);
    // The sheet opens tall enough that the still's age shows without a
    // drag.
    expect(
      tester.getBottomLeft(_inFrame(find.text('3 min ago'))).dy,
      lessThan(800),
    );
    await expand(tester);
    expect(find.text('Oxford St / Orchard St'), findsOneWidget);
    expect(find.text('Traffic camera · Faces east'), findsOneWidget);
    expect(find.text('A40 towards Marble Arch'), findsOneWidget);
    expect(find.text(CameraSheet.sourceText), findsOneWidget);
    expect(_inFrame(find.text('3 min ago')), findsOneWidget);
    expect(
      find.bySemanticsLabel('Traffic camera image, 3 minutes old'),
      findsOneWidget,
    );
    // Opened from the map, it says nothing of a line and has no back.
    expect(find.textContaining('On the'), findsNothing);
    expect(find.byTooltip('Back'), findsNothing);
    // The camera alone is on the map, centred at street zoom.
    expect(cameraMarker(angelCamera), findsNothing);
    expect(mapCamera(tester).zoom, closeTo(17, 0.01));

    // The age counts on between asks, and each minute it is asked again.
    await advance(tester, clock, const Duration(seconds: 40), step: second);
    expect(_inFrame(find.text('4 min ago')), findsOneWidget);
    final asked = images.requests.length;
    await advance(tester, clock, const Duration(minutes: 3), step: second);
    expect(images.requests.length, asked + 3);
    expect(images.requests.toSet(), {oxfordCamera});

    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(currentFocus(), const NearbyFocus());
  });

  testWidgets('on Nearby a camera in view shows as a dot from zoom 14 and '
      'as its marker from zoom 16; the dot opens the camera', (tester) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    await start(tester);
    final controller = mapController(tester);
    Future<void> zoomTo(double zoom) async {
      controller.move(oxfordCameraAt, zoom);
      await settle(tester);
    }

    await zoomTo(13.5);
    expect(_dot(oxfordCamera), findsNothing);
    expect(cameraMarker(oxfordCamera), findsNothing);

    await zoomTo(16.5);
    expect(cameraMarker(oxfordCamera), findsOneWidget);
    expect(_dot(oxfordCamera), findsNothing);

    await zoomTo(14.5);
    expect(_dot(oxfordCamera), findsOneWidget);
    expect(cameraMarker(oxfordCamera), findsNothing);
    expect(
      find.bySemanticsLabel(
        'Traffic camera, Oxford St / Orchard St, faces east',
      ),
      findsOneWidget,
    );

    await tester.tap(_dot(oxfordCamera));
    await settle(tester);
    expect(currentFocus(), const CameraFocus(oxfordCamera));
    expect(find.byType(CameraSheet), findsOneWidget);
  });

  testWidgets('a camera turned away, or one whose still cannot be had or is '
      'over an hour old, says so in its frame; Try again asks again', (
    tester,
  ) async {
    images.stills[oxfordCamera] = const StillTurnedAway();
    images.stills[angelCamera] = const StillFailing();
    await start(tester);

    focusService().push(const CameraFocus(oxfordCamera));
    await settle(tester);
    expect(_inFrame(find.text(CameraStill.turnedAwayText)), findsOneWidget);
    expect(_inFrame(find.text(CameraStill.retryText)), findsNothing);
    expect(find.text(CameraSheet.playText), findsNothing);

    focusService().replace(const CameraFocus(angelCamera));
    await settle(tester);
    expect(_inFrame(find.text(CameraStill.unavailableText)), findsOneWidget);

    images.stills[angelCamera] = const StillTaken(Duration(minutes: 70));
    await tester.tap(_inFrame(find.text(CameraStill.retryText)));
    await settle(tester);
    expect(_inFrame(find.text(CameraStill.unavailableText)), findsOneWidget);

    images.stills[angelCamera] = const StillTaken(Duration(minutes: 1));
    await tester.tap(_inFrame(find.text(CameraStill.retryText)));
    await settle(tester);
    expect(_inFrame(find.text(CameraStill.unavailableText)), findsNothing);
    expect(_inFrame(find.text('1 min ago')), findsOneWidget);
    // A view of "Home" says no facing and no detail.
    expect(find.text('Traffic camera'), findsOneWidget);
  });

  testWidgets('a still that never comes counts as failed after 15 s, and '
      'Try again asks again', (tester) async {
    images.stills[oxfordCamera] = const StillStalled();
    await start(tester);
    focusService().push(const CameraFocus(oxfordCamera));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    expect(_inFrame(find.text(CameraStill.unavailableText)), findsNothing);

    await tester.pump(const Duration(seconds: 11));
    await tester.pump();
    expect(_inFrame(find.text(CameraStill.unavailableText)), findsOneWidget);

    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 1));
    await tester.tap(_inFrame(find.text(CameraStill.retryText)));
    await settle(tester);
    expect(_inFrame(find.text('1 min ago')), findsOneWidget);
  });

  testWidgets('the camera list is asked for again, at most every 30 min, as '
      'the map is used', (tester) async {
    await start(tester);
    expect(client.cameras.listRequests, [null]);

    focusService().push(const CameraFocus(oxfordCamera));
    await settle(tester);
    expect(client.cameras.listRequests, [null]);

    clock.advance(const Duration(minutes: 31));
    focusService().pop();
    await settle(tester);
    expect(client.cameras.listRequests, [null, 'cameras-v1']);
  });

  testWidgets('with clips off the sheet offers none', (tester) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 2));
    await start(tester);
    focusService().push(const CameraFocus(oxfordCamera));
    await settle(tester);

    expect(_inFrame(find.text('2 min ago')), findsOneWidget);
    expect(find.text(CameraSheet.playText), findsNothing);
    expect(clips.clips, isEmpty);
  });

  testWidgets('with clips on, Play clip plays the clip in the frame, muted '
      'and once, then offers Replay; a missing clip says so', (tester) async {
    client.cameras.clipsBaseUrl = 'https://clips.example/';
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 2));
    images.stills[angelCamera] = const StillTaken(Duration(minutes: 2));
    clips.failing.add(Uri.parse('https://clips.example/cams/$angelCamera.mp4'));
    await start(tester);
    focusService().push(const CameraFocus(oxfordCamera));
    await settle(tester);
    await expand(tester);

    expect(find.bySemanticsLabel('Play 10 second clip'), findsOneWidget);
    await tester.tap(find.text(CameraSheet.playText));
    await tester.pump();
    await tester.pump();

    expect(
      clips.latest.url,
      Uri.parse('https://clips.example/cams/$oxfordCamera.mp4'),
    );
    expect(clips.latest.started, isTrue);
    expect(_inFrame(find.byKey(FakeClip.viewKey)), findsOneWidget);
    expect(_inFrame(find.text('Clip · 2 min ago')), findsOneWidget);
    expect(find.text(CameraSheet.playText), findsNothing);

    clips.latest.advance(0.5);
    await tester.pump();
    clips.latest.finish();
    await tester.pump();
    await tester.pump();

    expect(clips.latest.disposed, isTrue);
    expect(_inFrame(find.byKey(FakeClip.viewKey)), findsNothing);
    expect(find.text(CameraSheet.replayText), findsOneWidget);
    expect(_inFrame(find.text('2 min ago')), findsOneWidget);

    focusService().replace(const CameraFocus(angelCamera));
    await settle(tester);
    await expand(tester);
    await tester.tap(find.text(CameraSheet.playText));
    await tester.pump();
    await tester.pump();
    expect(find.text(CameraSheet.unavailableText), findsOneWidget);
  });

  testWidgets('a clip that fails part way gives the still back and says the '
      'clip is unavailable', (tester) async {
    client.cameras.clipsBaseUrl = 'https://clips.example/';
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 2));
    await start(tester);
    focusService().push(const CameraFocus(oxfordCamera));
    await settle(tester);
    await expand(tester);
    await tester.tap(find.text(CameraSheet.playText));
    await tester.pump();
    await tester.pump();
    clips.latest.advance(0.3);
    await tester.pump();
    expect(_inFrame(find.byKey(FakeClip.viewKey)), findsOneWidget);

    clips.latest.fail();
    await tester.pump();
    await tester.pump();

    expect(clips.latest.disposed, isTrue);
    expect(_inFrame(find.byKey(FakeClip.viewKey)), findsNothing);
    expect(_inFrame(find.text('2 min ago')), findsOneWidget);
    expect(find.text(CameraSheet.unavailableText), findsOneWidget);
    expect(find.text(CameraSheet.replayText), findsNothing);
  });

  testWidgets('a route whose cameras failed to load has them asked for again, '
      'and shows them on the map', (tester) async {
    client.live.heartbeat = true;
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: oxfordCamera, s: 500, offsetMetres: 6),
    ];
    await start(tester);
    client.cameras.error = Exception('down');
    focusService().push(const RouteFocus('73', RouteDirection.outbound));
    await advance(tester, clock, second);
    expect(client.cameras.routeRequests, hasLength(1));
    expect(cameraMarker(oxfordCamera), findsNothing);

    client.cameras.error = null;
    await advance(
      tester,
      clock,
      TrafficCameraService.retryDelay,
      step: second,
    );
    expect(client.cameras.routeRequests, hasLength(2));
    expect(cameraMarker(oxfordCamera), findsOneWidget);
  });

  testWidgets('the Route sheet ticks each camera on the strip and counts '
      'them; a tick opens the camera on that route', (tester) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    client.cameras.cameras.removeLast();
    client.cameras.addCamera(
      angelCamera,
      'CXR/Denmark St',
      lat: angelCameraAt.latitude,
      lon: angelCameraAt.longitude,
    );
    client.network.routeStopLists[('73', RouteDirection.outbound)] = RouteStops(
      lineId: '73',
      direction: RouteDirection.outbound,
      version: 'v1',
      stops: [
        for (final (i, name) in ['Victoria', 'Marble Arch', 'Euston'].indexed)
          busStop('stop$i', LatLng(51.50 + i * 0.01, -0.13), name: name),
      ],
      stopS: [0, 1000, 3000],
      terminusName: 'Waterloo  Station / Waterloo Road',
    );
    // The loop passes Oxford St twice.
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: oxfordCamera, s: 500, offsetMetres: 6),
      RouteCamera(cameraId: angelCamera, s: 1500, offsetMetres: 4),
      RouteCamera(cameraId: oxfordCamera, s: 2500, offsetMetres: 6),
    ];
    await start(tester);
    focusService().push(
      const RouteFocus('73', RouteDirection.outbound),
    );
    await settle(tester);
    await tester.drag(find.text('Route 73'), const Offset(0, -400));
    await settle(tester);

    expect(find.text('2 traffic cameras'), findsOneWidget);
    // Each camera once, at its first pass, with its facing when known and
    // TfL's abbreviations spelt out.
    expect(find.text('Oxford St / Orchard St · faces east'), findsOneWidget);
    expect(find.text('Charing Cross Rd / Denmark St'), findsOneWidget);
    expect(
      find.byKey(SpacingStrip.cameraKey(oxfordCamera, 500)),
      findsOneWidget,
    );
    expect(
      find.byKey(SpacingStrip.cameraKey(angelCamera, 1500)),
      findsOneWidget,
    );
    expect(
      find.byKey(SpacingStrip.cameraKey(oxfordCamera, 2500)),
      findsNothing,
    );
    double top(Finder finder) => tester.getTopLeft(finder).dy;
    expect(
      top(find.byKey(SpacingStrip.cameraKey(oxfordCamera, 500))),
      lessThan(top(find.text('Marble Arch'))),
    );
    expect(
      top(find.byKey(SpacingStrip.cameraKey(angelCamera, 1500))),
      greaterThan(top(find.text('Marble Arch'))),
    );

    await tester.tap(find.byKey(SpacingStrip.cameraKey(oxfordCamera, 500)));
    await settle(tester);

    expect(
      currentFocus(),
      const CameraFocus(
        oxfordCamera,
        from: RouteFocus('73', RouteDirection.outbound),
      ),
    );
    await expand(tester);
    expect(find.text('On the 73 towards Waterloo Station'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    expect(currentFocus(), const RouteFocus('73', RouteDirection.outbound));
  });

  testWidgets('on a desktop window a camera opens beside Nearby, and resting '
      'the pointer on a marker shows its card', (tester) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    // Oxford St, right of the panel at a desktop's first view.
    client.cameras.cameras.clear();
    client.cameras.addCamera(
      oxfordCamera,
      'Oxford St / Orchard St',
      lat: 51.5074,
      lon: -0.1200,
      view: 'East Facing (Home)',
    );
    await start(
      tester,
      size: const Size(1400, 900),
      rider: const LatLng(51.5074, -0.1200),
    );

    final at = screenOf(tester, const LatLng(51.5074, -0.1200));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1390, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(at);
    await tester.pump();
    await tester.pump();

    Finder inCard(Finder finder) =>
        find.descendant(of: find.byType(MapHoverCard), matching: finder);
    // Not until the pointer has rested.
    expect(inCard(find.text('Oxford St / Orchard St')), findsNothing);
    expect(images.requests, isEmpty);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(inCard(find.text('Oxford St / Orchard St')), findsOneWidget);
    expect(inCard(find.text('Faces east · 3 min ago')), findsOneWidget);
    expect(inCard(find.text('Camera images from TfL')), findsOneWidget);
    expect(images.requests, [oxfordCamera]);

    await tester.tap(cameraMarker(oxfordCamera), kind: PointerDeviceKind.mouse);
    await settle(tester);
    expect(currentFocus(), const CameraFocus(oxfordCamera));
    expect(find.byType(NearbySheet), findsOneWidget);
    expect(find.byType(CameraSheet), findsOneWidget);
    await mouse.moveTo(const Offset(1390, 10));
    await settle(tester);
  });

  testWidgets('the menu\'s Traffic cameras switch hides the markers and the '
      'Bus sheet\'s row, and is kept on the device', (tester) async {
    images.stills[oxfordCamera] = const StillTaken(Duration(minutes: 3));
    await start(tester);
    expect(cameraMarker(oxfordCamera), findsOneWidget);

    await tester.tap(find.byTooltip('Menu'));
    await settle(tester);
    await tester.tap(find.text('Traffic cameras'));
    await settle(tester);
    await tester.tapAt(const Offset(200, 40));
    await settle(tester);

    expect(cameraMarker(oxfordCamera), findsNothing);

    final stored = await storedPreferences();
    expect(stored[TrafficCameraService.shownKey], isFalse);

    // Off on the next start too, and the Bus sheet has no row.
    client.cameras.routes[('73', RouteDirection.outbound)] = [
      RouteCamera(cameraId: oxfordCamera, s: 1400, offsetMetres: 6),
    ];
    client.arrivals.journeys['LTZ1001'] = busJourney(
      clock.now,
      vehicle: liveBus(
        'LTZ1001',
        at: const LatLng(51.5070, -0.1290),
        recordedAt: clock.now,
        s: 1000,
      ),
    );
    await start(tester, preferences: stored);
    await settle(tester);
    expect(cameraMarker(oxfordCamera), findsNothing);
    focusService().push(const BusFocus('LTZ1001'));
    await settle(tester);
    expect(find.byType(BusSheet), findsOneWidget);
    expect(find.textContaining('Camera ahead'), findsNothing);
  });
}
