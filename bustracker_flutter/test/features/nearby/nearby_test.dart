import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/location_dot/location_dot.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/device_favourites.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// Where the rider stands in these tests: Angel, well away from the map's
/// first view.
const _rider = LatLng(51.5320, -0.1060);

/// The map's first centre.
const _mapCentre = LatLng(51.5074, -0.1278);

/// The Nearby list's requests: the map's own stop requests ask for more.
Iterable<({double minLat, double minLon, double maxLat, double maxLon})>
_nearbyRequests(FakeClient client) => client.network.stopSummaryRequests
    .where((r) => r.limit == 10)
    .map(
      (r) => (
        minLat: r.minLat,
        minLon: r.minLon,
        maxLat: r.maxLat,
        maxLon: r.maxLon,
      ),
    );

/// Expects the last Nearby request to be a box around [centre].
void _expectAround(FakeClient client, LatLng centre) {
  final box = _nearbyRequests(client).last;
  expect((box.minLat + box.maxLat) / 2, closeTo(centre.latitude, 1e-9));
  expect((box.minLon + box.maxLon) / 2, closeTo(centre.longitude, 1e-9));
}

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  late FakeClient client;

  setUp(() => client = FakeClient());

  testWidgets('with location allowed, Nearby lists the stops nearest the '
      'rider first with their distance and lines, and shows the rider on the '
      'map', (tester) async {
    client.network
      ..addStop(
        'far',
        'Islington Green',
        lat: north(_rider, 300).latitude,
        lon: _rider.longitude,
        letter: 'J',
        towards: 'Highbury',
        lines: ['38', '73'],
      )
      ..addStop(
        'near',
        'Angel Station',
        lat: north(_rider, 100).latitude,
        lon: _rider.longitude,
        letter: 'F',
        towards: 'Oxford Circus',
        lines: ['476'],
      )
      ..addStop(
        'middle',
        'Liverpool Road',
        lat: north(_rider, 200).latitude,
        lon: _rider.longitude,
      )
      // 997 m away, to the north-east.
      ..addStop(
        'corner',
        'Essex Road',
        lat: north(_rider, 750).latitude,
        lon: _rider.longitude + 0.0095,
        towards: 'Newington Green',
      );
    await pumpApp(
      tester,
      client: client,
      location: FakeLocation(position: _rider),
    );

    expect(find.text('Stops near you'), findsOneWidget);
    _expectAround(client, _rider);
    expect(
      _top(tester, 'Angel Station'),
      lessThan(_top(tester, 'Liverpool Road')),
    );
    expect(
      _top(tester, 'Liverpool Road'),
      lessThan(_top(tester, 'Islington Green')),
    );
    expect(find.text('towards Oxford Circus · 100 m'), findsOneWidget);
    expect(find.text('200 m'), findsOneWidget);
    expect(find.text('towards Highbury · 300 m'), findsOneWidget);
    expect(find.text('476'), findsOneWidget);
    expect(find.text('38'), findsOneWidget);
    expect(find.text('See the stops near you'), findsNothing);

    final dot = tester.widget<LocationDot>(find.byType(LocationDot));
    expect(dot.position, _rider);
    // The map went to the rider, close enough to see the stops.
    final camera = mapCamera(tester);
    expect(camera.zoom, 16);
    expect(camera.visibleBounds.contains(_rider), isTrue);

    await tester.drag(find.text('Islington Green'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('towards Newington Green · 1.0 km'), findsOneWidget);
  });

  testWidgets('the list follows the rider only once they move 25 m', (
    tester,
  ) async {
    final location = FakeLocation(position: _rider);
    await pumpApp(tester, client: client, location: location);
    _expectAround(client, _rider);
    final before = _nearbyRequests(client).length;

    location.moveTo(north(_rider, 10));
    await tester.pumpAndSettle();
    expect(_nearbyRequests(client), hasLength(before));
    expect(
      tester.widget<LocationDot>(find.byType(LocationDot)).position,
      _rider,
    );

    final moved = north(_rider, 40);
    location.moveTo(moved);
    await tester.pumpAndSettle();
    expect(_nearbyRequests(client), hasLength(before + 1));
    _expectAround(client, moved);
  });

  testWidgets('never asked, Nearby explains first; declined, it lists the '
      'stops around the map centre and follows the map', (tester) async {
    client.network.addStop(
      'strand',
      'Strand',
      lat: 51.5080,
      lon: -0.1270,
      letter: 'S',
      towards: 'Aldwych',
    );
    final location = FakeLocation(
      access: LocationAccess.denied,
      onRequest: LocationAccess.denied,
    );
    await pumpApp(tester, client: client, location: location);

    expect(find.text('See the stops near you'), findsOneWidget);
    expect(location.requests, 0);
    expect(find.text('Stops near the map centre'), findsOneWidget);
    _expectAround(client, _mapCentre);

    await tester.tap(find.widgetWithText(FilledButton, 'Use my location'));
    await tester.pumpAndSettle();

    expect(location.requests, 1);
    expect(find.text('See the stops near you'), findsNothing);
    expect(find.byType(LocationDot), findsNothing);
    // Not near the rider, so no distance.
    expect(find.text('towards Aldwych'), findsOneWidget);

    const elsewhere = LatLng(51.5150, -0.1000);
    mapController(tester).move(elsewhere, 14);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    _expectAround(client, elsewhere);

    // The next start does not explain again, but can still ask.
    await pumpApp(
      tester,
      client: client,
      location: FakeLocation(access: LocationAccess.denied),
      preferences: await storedPreferences(),
    );
    expect(find.text('See the stops near you'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Use my location'), findsOneWidget);
  });

  testWidgets('choosing Not now lists the stops around the map centre '
      'without the system prompt', (tester) async {
    final location = FakeLocation(access: LocationAccess.denied);
    await pumpApp(tester, client: client, location: location);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(location.requests, 0);
    expect(find.text('See the stops near you'), findsNothing);
    expect(find.text('Stops near the map centre'), findsOneWidget);
  });

  testWidgets('denied for good, Nearby offers the phone\'s settings and '
      'lists the stops around the map centre', (tester) async {
    final location = FakeLocation(access: LocationAccess.deniedForever);
    await pumpApp(tester, client: client, location: location);

    expect(find.text('Location is off for this app'), findsOneWidget);
    expect(find.text('Stops near the map centre'), findsOneWidget);
    _expectAround(client, _mapCentre);

    await tester.tap(find.widgetWithText(FilledButton, 'Open settings'));
    await tester.pumpAndSettle();
    expect(location.settingsOpened, 1);
    expect(location.requests, 0);
  });

  testWidgets('with location services off, Nearby says so and lists the '
      'stops around the map centre', (tester) async {
    await pumpApp(
      tester,
      client: client,
      location: FakeLocation(access: LocationAccess.servicesOff),
    );

    expect(find.text('Your phone’s location is off'), findsOneWidget);
    expect(find.text('Stops near the map centre'), findsOneWidget);
    expect(find.byType(LocationDot), findsNothing);
    _expectAround(client, _mapCentre);
  });

  testWidgets('stops that fail to load say so, and Try again asks again', (
    tester,
  ) async {
    const failed = 'Couldn’t load the stops nearby.';
    client.network
      ..addStop('strand', 'Strand', lat: 51.5080, lon: -0.1270)
      ..error = Exception('offline');
    await pumpApp(tester, client: client);
    expect(find.text(failed), findsOneWidget);

    client.network.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsNothing);
    expect(find.text('Strand'), findsOneWidget);
  });

  testWidgets('favourites show as chips, and a chip opens its stop or '
      'route', (tester) async {
    client.network
      ..addStop(
        '490000007F',
        'Angel Station',
        lat: 51.5320,
        lon: -0.1060,
        letter: 'F',
      )
      ..addLine('73');
    final favourites = DeviceFavourites(client.network)
      ..addStop('490000007F')
      ..addRoute('73', direction: RouteDirection.inbound);
    await pumpApp(tester, client: client, preferences: favourites.preferences);

    expect(find.text('Angel Station (F)'), findsOneWidget);
    expect(find.text('Route 73'), findsOneWidget);

    await tester.tap(find.text('Angel Station (F)'));
    await tester.pumpAndSettle();
    expect(currentFocus(), const StopFocus('490000007F'));
    expect(find.byType(NearbySheet), findsNothing);

    focusService().pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Route 73'));
    await tester.pumpAndSettle();
    expect(currentFocus(), const RouteFocus('73', RouteDirection.inbound));
  });

  testWidgets('tapping a stop in the list opens it', (tester) async {
    client.network.addStop(
      'strand',
      'Strand',
      lat: 51.5080,
      lon: -0.1270,
      letter: 'S',
    );
    await pumpApp(tester, client: client);

    await tester.tap(find.text('Strand'));
    await tester.pumpAndSettle();

    expect(currentFocus(), const StopFocus('strand'));
    expect(find.byType(NearbySheet), findsNothing);
  });
}
