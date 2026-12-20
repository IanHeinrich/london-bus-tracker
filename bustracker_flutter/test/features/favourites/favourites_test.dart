import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/favourite_star.dart';
import 'package:flutter/material.dart' show ActionChip;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/device_favourites.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _angel = '490000007F';

void main() {
  late FakeClient client;

  setUp(() {
    client = FakeClient();
    client.network
      ..addStop(
        _angel,
        'Angel Station',
        lat: 51.5320,
        lon: -0.1060,
        letter: 'F',
      )
      ..addLine('73');
  });

  /// Shows [focus] on the map.
  Future<void> open(WidgetTester tester, MapFocus focus) async {
    focusService().push(focus);
    await tester.pumpAndSettle();
  }

  /// Back to Nearby.
  Future<void> home(WidgetTester tester) async {
    focusService().reset();
    await tester.pumpAndSettle();
  }

  testWidgets('starring a stop and a route keeps them on the device, so '
      'they are there again on the next start, and unstarring removes '
      'them', (tester) async {
    await pumpApp(tester, client: client);
    expect(find.text('Angel Station (F)'), findsNothing);

    await open(tester, const StopFocus(_angel));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();
    expect(find.byTooltip(FavouriteStar.removeTooltip), findsOneWidget);

    await home(tester);
    await open(tester, const RouteFocus('73', RouteDirection.inbound));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();
    await home(tester);
    expect(find.byType(NearbySheet), findsOneWidget);
    expect(find.text('Angel Station (F)'), findsOneWidget);
    expect(find.text('Route 73'), findsOneWidget);

    await pumpApp(
      tester,
      client: client,
      preferences: await storedPreferences(),
    );
    expect(find.text('Angel Station (F)'), findsOneWidget);
    expect(find.text('Route 73'), findsOneWidget);

    await tester.tap(find.text('Route 73'));
    await tester.pumpAndSettle();
    expect(
      focusService().current,
      const RouteFocus('73', RouteDirection.inbound),
    );
    expect(find.byTooltip(FavouriteStar.removeTooltip), findsOneWidget);

    await home(tester);
    await open(tester, const StopFocus(_angel));
    await tester.tap(find.byTooltip(FavouriteStar.removeTooltip));
    await tester.pumpAndSettle();
    expect(find.byTooltip(FavouriteStar.addTooltip), findsOneWidget);

    await pumpApp(
      tester,
      client: client,
      preferences: await storedPreferences(),
    );
    expect(find.text('Angel Station (F)'), findsNothing);
    expect(find.text('Route 73'), findsOneWidget);
  });

  testWidgets('past the most favourites a star says why and leaves the list '
      'as it was', (tester) async {
    final seeded = DeviceFavourites(client.network);
    for (var i = 0; i < FavouritesService.maxFavourites; i++) {
      client.network.addStop('s$i', 'Stop $i', lat: 51.6, lon: 0.1);
      seeded.addStop('s$i');
    }
    await pumpApp(tester, client: client, preferences: seeded.preferences);
    await open(tester, const StopFocus(_angel));

    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();

    expect(
      find.text('You have the most favourites allowed. Remove one first.'),
      findsOneWidget,
    );
    expect(find.byTooltip(FavouriteStar.addTooltip), findsOneWidget);
    await home(tester);
    expect(
      find.byType(ActionChip),
      findsNWidgets(FavouritesService.maxFavourites),
    );
    expect(find.text('Angel Station (F)'), findsNothing);
  });

  testWidgets('favourites that cannot be read are an empty list, not a '
      'failure, and are kept aside, not lost, by the next star', (
    tester,
  ) async {
    await pumpApp(
      tester,
      client: client,
      preferences: {FavouritesService.storageKey: 'not json'},
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(NearbySheet), findsOneWidget);
    await open(tester, const StopFocus(_angel));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();
    expect(find.byTooltip(FavouriteStar.removeTooltip), findsOneWidget);

    final stored = await storedPreferences();
    expect(stored[FavouritesService.unreadableKey], 'not json');

    await pumpApp(
      tester,
      client: client,
      preferences: {...stored, FavouritesService.storageKey: 'also not json'},
    );
    await open(tester, const StopFocus(_angel));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();
    final again = await storedPreferences();
    expect(again[FavouritesService.unreadableKey], 'not json');
    expect(again['${FavouritesService.unreadableKey}.2'], 'also not json');
  });

  testWidgets('entries that cannot be read count towards the most '
      'favourites', (tester) async {
    final seeded = DeviceFavourites(client.network);
    for (var i = 0; i < FavouritesService.maxFavourites - 1; i++) {
      client.network.addStop('s$i', 'Stop $i', lat: 51.6, lon: 0.1);
      seeded.addStop('s$i');
    }
    seeded.addRawStop({'stop': 'from a later version'});
    await pumpApp(tester, client: client, preferences: seeded.preferences);
    await open(tester, const StopFocus(_angel));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();

    expect(
      find.text('You have the most favourites allowed. Remove one first.'),
      findsOneWidget,
    );
  });

  testWidgets('one entry that cannot be read leaves the others, and is '
      'still stored after a star', (tester) async {
    final unreadable = {
      'stop': {'naptanId': 7},
      'fromALaterVersion': true,
    };
    final seeded = DeviceFavourites(client.network)
      ..addRawStop(unreadable)
      ..addStop(_angel)
      ..addRawRoute({'line': 'not a line'});
    await pumpApp(tester, client: client, preferences: seeded.preferences);
    expect(find.text('Angel Station (F)'), findsOneWidget);

    await open(tester, const RouteFocus('73', RouteDirection.inbound));
    await tester.tap(find.byTooltip(FavouriteStar.addTooltip));
    await tester.pumpAndSettle();
    await home(tester);
    expect(find.text('Angel Station (F)'), findsOneWidget);
    expect(find.text('Route 73'), findsOneWidget);

    final stored =
        jsonDecode(
              (await storedPreferences())[FavouritesService.storageKey]!
                  as String,
            )
            as Map<String, dynamic>;
    expect(stored['stops'], hasLength(2));
    expect(stored['stops'], contains(equals(unreadable)));
    expect(stored['routes'], hasLength(2));
    expect(stored['routes'], contains(equals({'line': 'not a line'})));
  });
}
