import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/main.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/appearance_service.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/camera_clip_player.dart';
import 'package:bustracker_flutter/services/traffic_camera_images.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/line_status_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/live_bus_positions.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/map_style_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/services/update_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked_services/stacked_services.dart';

import 'fake_camera_images.dart';
import 'fake_client.dart';
import 'fake_clip_player.dart';
import 'fake_clock.dart';
import 'fake_install_source.dart';
import 'fake_location.dart';
import 'fake_map_tiles.dart';
import 'fake_update_source.dart';

/// Registers the real services over the fakes and pumps the whole app with
/// the phone set to [brightness]. The map's tiles come from [tiles], which
/// records what was asked for; they are never fetched from anywhere real.
///
/// The server is [client], the device clock [clock] and the retries'
/// randomness [random] (always the middle value), fresh fakes by default,
/// and the device's stored preferences start as [preferences] (empty by
/// default): pass what an earlier run stored to start again. The server's
/// clock is [clock] unless the test set [FakeClient.serverNow].
///
/// The device's location is [location], by default allowed with no fix yet,
/// so Nearby lists the stops around the map's centre.
///
/// The traffic cameras' stills come from [cameraImages], stamped with the
/// server's clock, and their clips play through [clips]; fresh fakes by
/// default.
///
/// The browser's install route is [install], by default none, as off the
/// web.
///
/// The maps draw [buses], by default the live buses as the app does, with
/// the frame-time readout if [showFps]. Animating buses never settle, so
/// then this pumps a few frames instead and leaves the rest to the test.
///
/// The web host's live version is [update], by default none, and the app
/// was built as [appBuild], by default a dev build, which never checks.
///
/// The screen is [size] logical pixels, by default a phone's.
///
/// The app is opened at [address], as a browser's address bar would open
/// it, by default `/` as a phone always does.
Future<FakeMapTiles> pumpApp(
  WidgetTester tester, {
  Brightness brightness = Brightness.light,
  FakeMapTiles? tiles,
  FakeClient? client,
  FakeClock? clock,
  FakeRandom? random,
  Map<String, Object>? preferences,
  BusPositionsProvider? buses,
  FakeLocation? location,
  FakeCameraImages? cameraImages,
  FakeClipPlayer? clips,
  FakeInstallSource? install,
  FakeUpdateSource? update,
  String appBuild = '',
  bool showFps = false,
  Size size = const Size(400, 800),
  String address = '/',
}) async {
  tester.platformDispatcher.defaultRouteNameTestValue = address;
  addTearDown(() => tester.platformDispatcher.defaultRouteNameTestValue = '/');
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

  final fakeTiles = tiles ?? FakeMapTiles();
  await locator.reset();
  locator.registerSingleton(NavigationService());
  locator.registerSingleton(DialogService());
  locator.registerSingleton(MapStyleService(tiles: fakeTiles.provider));
  SharedPreferences.setMockInitialValues(preferences ?? {});
  final fakeClient = client ?? FakeClient();
  final fakeClock = clock ?? FakeClock();
  fakeClient.serverNow ??= () => fakeClock.now;
  final fakeRandom = random ?? FakeRandom();
  final api = ApiService(client: fakeClient, clock: fakeClock.monotonic());
  locator.registerSingleton(api);
  locator.registerSingleton(
    LiveService(client: fakeClient, random: fakeRandom),
  );
  locator.registerSingleton(
    RouteShapeService(api: api, clock: fakeClock.monotonic()),
  );
  locator.registerSingleton(MapFocusService());
  locator.registerSingleton(NetworkService(api: api));
  locator.registerSingleton(FavouritesService());
  final locationService = LocationService(source: location ?? FakeLocation());
  addTearDown(locationService.dispose);
  locator.registerSingleton(locationService);
  final installService = InstallService(
    source: install ?? FakeInstallSource(),
    now: () => fakeClock.now,
  );
  addTearDown(installService.dispose);
  locator.registerSingleton(installService);
  locator.registerSingleton(
    UpdateService(
      source: update ?? FakeUpdateSource(),
      build: appBuild,
      now: () => fakeClock.now,
    ),
  );
  locator.registerSingleton(
    ArrivalsService(api: api, clock: fakeClock.monotonic(), random: fakeRandom),
  );
  locator.registerSingleton(SearchService(api: api));
  locator.registerSingleton(LineStatusService(api: api));
  locator.registerSingleton(
    TrafficCameraService(api: api, clock: fakeClock.monotonic()),
  );
  final images = cameraImages ?? FakeCameraImages();
  images.serverNow = () => fakeClient.now;
  locator.registerSingleton(
    TrafficCameraImages(
      source: images,
      api: api,
      arrivals: locator<ArrivalsService>(),
    ),
  );
  locator.registerSingleton<CameraClipPlayer>(clips ?? FakeClipPlayer());
  final appearance = AppearanceService();
  await appearance.load();
  locator.registerSingleton(appearance);

  final BusPositionsProvider provider;
  if (buses != null) {
    provider = buses;
  } else {
    final live = LiveBusPositions(clock: fakeClock.monotonic);
    addTearDown(() async {
      // A failed test leaves the app mounted, and its map would restyle the
      // buses as it unmounts later, after they were disposed.
      await tester.pumpWidget(const SizedBox());
      live.dispose();
    });
    provider = live;
  }
  // Unmount any earlier app first: the navigator's global key would
  // otherwise carry its screens, and their view models, into this one.
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MainApp(buses: provider, showFps: showFps));
  if (provider.isAnimating) {
    await pumpFrames(tester, 5);
  } else {
    await settle(tester);
  }
  return fakeTiles;
}

/// What the app has stored on the device so far, to pass to [pumpApp] as
/// its `preferences` for the next start.
Future<Map<String, Object>> storedPreferences() async {
  final preferences = await SharedPreferences.getInstance();
  return {for (final key in preferences.getKeys()) key: preferences.get(key)!};
}

/// Pumps until nothing is scheduled, then 3 s on and until nothing is
/// scheduled again, so that no short timer is left pending when a test
/// ends.
Future<void> settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 3));
  await tester.pumpAndSettle();
}

/// Pumps [count] frames 1/60 s apart, for screens that never settle.
Future<void> pumpFrames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}
