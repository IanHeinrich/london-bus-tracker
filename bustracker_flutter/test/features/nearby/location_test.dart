import 'dart:async';

import 'package:bustracker_flutter/features/map/widgets/map_buttons/map_buttons.dart';
import 'package:bustracker_flutter/features/map/widgets/location_dot/location_dot.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fake_client.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _rider = LatLng(51.5320, -0.1060);

void main() {
  late FakeClient client;
  late FakeLocation location;

  setUp(() {
    client = FakeClient();
    location = FakeLocation(position: _rider);
  });

  Future<void> start(
    WidgetTester tester, {
    Map<String, Object>? preferences,
  }) async {
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await pumpApp(
      tester,
      client: client,
      location: location,
      preferences: preferences,
    );
  }

  testWidgets('the rider is followed only in the foreground', (tester) async {
    await start(tester);
    expect(location.listeners, 1);

    await moveLifecycle(tester, AppLifecycleState.paused);
    expect(location.listeners, 0);

    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(location.listeners, 1);
    expect(find.byType(LocationDot), findsOneWidget);
  });

  testWidgets('failed fixes are let go before following again, so nothing '
      'is left listening in the background', (tester) async {
    await start(tester);

    // A blip: still allowed, so following starts again, once.
    location.failFixes(Exception('fix lost'));
    await tester.pumpAndSettle();
    expect(location.listeners, 1);

    // Location services go off.
    location.access = LocationAccess.servicesOff;
    location.failFixes(Exception('services off'));
    await tester.pumpAndSettle();
    expect(location.listeners, 0);
    expect(find.text('Your phone’s location is off'), findsOneWidget);
    expect(find.byType(LocationDot), findsNothing);

    // Turned back on in the phone's settings, then back to the app.
    location.access = LocationAccess.granted;
    await moveLifecycle(tester, AppLifecycleState.paused);
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(location.listeners, 1);
    expect(find.byType(LocationDot), findsOneWidget);

    await moveLifecycle(tester, AppLifecycleState.paused);
    expect(location.listeners, 0);
  });

  testWidgets('a prompt the platform fails, as when one is already showing, '
      'leaves the rationale up', (tester) async {
    location = FakeLocation(access: LocationAccess.denied)
      ..requestError = Exception('a prompt is already showing');
    await start(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Use my location'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(location.requests, 1);
    expect(find.text('See the stops near you'), findsOneWidget);
  });

  testWidgets('a check the platform fails leaves Nearby around the map '
      'centre', (tester) async {
    location = FakeLocation(position: _rider)
      ..checkError = Exception('location unavailable');
    await start(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Stops near the map centre'), findsOneWidget);
    expect(find.byType(LocationDot), findsNothing);
    expect(location.listeners, 0);
  });

  /// Taps My location, letting the request answer without settling, as
  /// the button spins while it waits for a fix.
  Future<void> tapMyLocation(WidgetTester tester) async {
    await tester.tap(find.byTooltip('My location'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('allowed with no fix yet, Nearby says it is finding the rider, '
      'then that it could not yet after 20 s, and moves to the rider when '
      'the fix comes', (tester) async {
    location = FakeLocation();
    await start(tester);

    expect(find.text('Finding your location…'), findsOneWidget);
    expect(find.text('Stops near the map centre'), findsOneWidget);

    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Finding your location…'), findsNothing);
    expect(find.text('Couldn’t find your location yet'), findsOneWidget);
    expect(location.listeners, 1);

    location.moveTo(_rider);
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t find your location yet'), findsNothing);
    expect(find.text('Stops near you'), findsOneWidget);
    expect(find.byType(LocationDot), findsOneWidget);
  });

  testWidgets('My location with no fix yet spins until the fix comes, then '
      'goes there', (tester) async {
    location = FakeLocation();
    await start(tester);

    await tapMyLocation(tester);
    expect(
      find.descendant(
        of: find.byTooltip('My location'),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );

    location.moveTo(_rider);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.my_location), findsOneWidget);
  });

  testWidgets('a failed fix keeps listening and finding', (tester) async {
    location = FakeLocation();
    await start(tester);

    location.failFixes(TimeoutException('no fix in time'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(location.listeners, 1);
    expect(find.text('Finding your location…'), findsOneWidget);

    location.moveTo(_rider);
    await tester.pumpAndSettle();
    expect(find.text('Stops near you'), findsOneWidget);
  });

  testWidgets('a prompt dismissed from My location says so, and tapping '
      'again asks again', (tester) async {
    location = FakeLocation(
      access: LocationAccess.denied,
      onRequest: LocationAccess.denied,
    );
    await start(tester, preferences: {LocationService.askedKey: true});

    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    expect(location.requests, 1);
    expect(find.text(MapButtons.notAllowedPhone), findsOneWidget);

    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    expect(location.requests, 2);
    expect(find.text(MapButtons.notAllowedPhone), findsOneWidget);
  });

  testWidgets('My location before the first check asks at once, as the '
      'answer to the tap', (tester) async {
    location = FakeLocation(
      access: LocationAccess.denied,
      onRequest: LocationAccess.granted,
      position: _rider,
    )..checkError = Exception('not checked yet');
    await start(tester);
    expect(location.requests, 0);

    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    expect(location.requests, 1);
    expect(find.text('Stops near you'), findsOneWidget);
  });

  for (final (name, access, message) in [
    (
      'My location with the phone\'s location off says so, and turning it on '
          'later does not move the camera to the rider',
      LocationAccess.servicesOff,
      MapButtons.servicesOff,
    ),
    (
      'a prompt dismissed from My location does not move the camera to the '
          'rider when location is allowed later',
      LocationAccess.denied,
      MapButtons.notAllowedPhone,
    ),
  ]) {
    testWidgets(name, (tester) async {
      const stop = LatLng(51.5074, -0.1278);
      client.network.addStop(
        'stop',
        'Charing Cross',
        lat: stop.latitude,
        lon: stop.longitude,
      );
      location = FakeLocation(access: access, position: _rider);
      await start(tester, preferences: {LocationService.askedKey: true});
      focusService().push(const StopFocus('stop'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();
      expect(location.requests, 1);
      expect(find.text(message), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      // Allowed in the phone's settings, then back to the app.
      location.access = LocationAccess.granted;
      await moveLifecycle(tester, AppLifecycleState.paused);
      await moveLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(LocationDot), findsOneWidget);
      const distance = Distance();
      final centre = mapCamera(tester).center;
      expect(
        distance(centre, stop),
        lessThan(distance(centre, _rider)),
      );
    });
  }
}
