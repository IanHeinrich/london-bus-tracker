import 'package:bustracker_flutter/features/map/views/map/map_view.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_map_tiles.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _attribution = '© OpenMapTiles © OpenStreetMap contributors';

final _tileAddress = RegExp(r'/tiles/v1/(light|dark)/(\d+)/(\d+)/(\d+)\.webp$');

/// The style named in each tile address asked for.
Set<String> _styles(Iterable<String> requests) => {
  for (final url in requests) _tileAddress.firstMatch(url)!.group(1)!,
};

const _trafalgarSquare = LatLng(51.5080, -0.1281);
const _kingsCross = LatLng(51.5308, -0.1238);
const _croydon = LatLng(51.3762, -0.0982);
const _kingston = LatLng(51.4123, -0.3007);

/// The zoom of each tile address asked for.
Set<int> _zooms(Iterable<String> requests) => {
  for (final url in requests)
    int.parse(_tileAddress.firstMatch(url)!.group(2)!),
};

/// Runs [body] with debugPrint silenced.
///
/// flutter_map prints each tile that fails. The app's own provider turns a
/// failure into a transparent tile and never gets that far; the fake fails
/// harder, and its lines would only crowd the test output.
Future<T> _quietly<T>(Future<T> Function() body) async {
  final print = debugPrint;
  debugPrint = (message, {wrapWidth}) {};
  try {
    return await body();
  } finally {
    debugPrint = print;
  }
}

void main() {
  const styles = {Brightness.light: 'light', Brightness.dark: 'dark'};
  const land = {
    Brightness.light: Color(0xFFF2F0EB),
    Brightness.dark: Color(0xFF14171B),
  };

  for (final brightness in Brightness.values) {
    testWidgets('the app starts on a map of central London drawn from the '
        '${styles[brightness]} tiles, ${brightness.name} like the phone, on '
        'its land colour', (tester) async {
      final tiles = await pumpApp(tester, brightness: brightness);

      expect(find.byType(MapView), findsOneWidget);
      final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
      expect(map.options.initialCenter, const LatLng(51.5074, -0.1278));
      expect(map.options.backgroundColor, land[brightness]);
      final palette = Theme.of(
        tester.element(find.byType(FlutterMap)),
      ).extension<AppPalette>()!;
      expect(palette.brightness, brightness);
      expect(tiles.requests, isNotEmpty);
      expect(_styles(tiles.requests), {styles[brightness]});
      expect(find.text(_attribution), findsOneWidget);
    });
  }

  testWidgets('the phone turning dark switches the map to the dark tiles', (
    tester,
  ) async {
    final tiles = await pumpApp(tester);
    tiles.requests.clear();

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await settle(tester);

    expect(tiles.requests, isNotEmpty);
    expect(_styles(tiles.requests), {'dark'});
  });

  testWidgets('tiles the server does not have leave the land colour, '
      'without an error', (tester) async {
    final tiles = await _quietly(() async {
      final tiles = await pumpApp(tester, tiles: FakeMapTiles(missing: true));
      await settle(tester);
      return tiles;
    });

    expect(tiles.requests, isNotEmpty);
    expect(tester.takeException(), isNull);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.options.backgroundColor, land[Brightness.light]);
    expect(find.byType(MapView), findsOneWidget);
    expect(find.text(_attribution), findsOneWidget);
  });

  testWidgets('tiles that failed offline are asked for again when the live '
      'stream comes back after failing, and not when it first connects', (
    tester,
  ) async {
    final client = FakeClient();
    final clock = FakeClock();
    final tiles = FakeMapTiles(online: false);
    await _quietly(
      () => pumpApp(tester, client: client, clock: clock, tiles: tiles),
    );
    final failed = {...tiles.requests};
    expect(failed, isNotEmpty);

    tiles.requests.clear();
    tiles.online = true;
    client.live.latest.send(snapshot(clock.now, const []));
    await tester.pump();
    expect(tiles.requests, isEmpty);

    client.live.latest.fail(Exception('dropped'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(tiles.requests, isEmpty);

    expect(client.live.streams, hasLength(2));
    client.live.latest.send(snapshot(clock.now, const []));
    await tester.pump();
    await tester.pump();
    expect(tiles.requests, containsAll(failed));
  });

  testWidgets('tiles that failed offline are asked for again when the app '
      'comes back to the foreground', (tester) async {
    final tiles = FakeMapTiles(online: false);
    await _quietly(() => pumpApp(tester, tiles: tiles));
    final failed = {...tiles.requests};
    expect(failed, isNotEmpty);

    tiles.requests.clear();
    tiles.online = true;
    await moveLifecycle(tester, AppLifecycleState.inactive);
    expect(tiles.requests, isEmpty);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    expect(tiles.requests, containsAll(failed));
  });

  for (final (name, centre, zoom, zooms) in [
    (
      'inner London at zoom 17 has zoom 17 tiles over the enlarged zoom 16 '
          'ones',
      _trafalgarSquare,
      17.0,
      {16, 17},
    ),
    (
      'past zoom 17 inner London enlarges its zoom 17 tiles',
      _trafalgarSquare,
      18.0,
      {16, 17},
    ),
    (
      'outside inner London at zoom 17 the map enlarges zoom 16 tiles and '
          'asks for no zoom 17 ones',
      _croydon,
      17.0,
      {16},
    ),
    (
      'outside inner London past zoom 17 the map still enlarges zoom 16 tiles',
      _kingston,
      18.0,
      {16},
    ),
    (
      'at zoom 16 inner London asks for no zoom 17 tiles',
      _trafalgarSquare,
      16.0,
      {16},
    ),
    (
      'between zooms 16 and 17 inner London asks for no zoom 17 tiles',
      _kingsCross,
      16.4,
      {16},
    ),
    (
      'zoomed out past 8 the map shrinks zoom 8 tiles',
      const LatLng(51.5074, -0.1278),
      6.0,
      {8},
    ),
  ]) {
    testWidgets(name, (tester) async {
      final tiles = await pumpApp(tester);
      tiles.requests.clear();
      mapController(tester).move(centre, zoom);
      await settle(tester);
      expect(tiles.requests, isNotEmpty);
      expect(_zooms(tiles.requests), zooms);
    });
  }
}
