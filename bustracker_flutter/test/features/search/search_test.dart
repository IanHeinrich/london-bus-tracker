import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/map/views/map/map_view.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/search/views/search/search_view.dart';
import 'package:bustracker_flutter/features/search/widgets/search_results/search_results_list.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/search_service.dart';
import 'package:bustracker_flutter/ui/common/busy_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

const _rider = LatLng(51.5320, -0.1060);

/// A desktop browser window.
const _desktop = Size(1400, 900);

Future<void> _openSearch(WidgetTester tester) async {
  await tester.tap(find.text('Search stops or routes'));
  await tester.pumpAndSettle();
  expect(find.byType(SearchView), findsOneWidget);
}

/// Types [text] and waits for the answer, the debounce included.
Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pumpAndSettle();
}

void main() {
  late FakeClient client;

  setUp(() {
    client = FakeClient();
    client.network
      ..addLine('73')
      ..addLine('73A')
      ..addLine('476')
      ..addStop(
        '490000007F',
        'Angel Station',
        lat: 51.5320,
        lon: -0.1060,
        letter: 'F',
        towards: 'Oxford Circus',
        lines: ['476', '73'],
      )
      ..addStop(
        '490000008G',
        'Angel Road',
        lat: 51.6100,
        lon: -0.0500,
        towards: 'Edmonton',
        lines: ['34'],
      );
  });

  testWidgets('typing sends one search once the typing pauses, near the '
      'rider', (tester) async {
    await pumpApp(
      tester,
      client: client,
      location: FakeLocation(position: _rider),
    );
    await _openSearch(tester);

    final field = find.byType(TextField);
    await tester.enterText(field, 'ang');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'ange');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(field, 'angel');
    await tester.pump(const Duration(milliseconds: 299));
    expect(client.search.queries, isEmpty);

    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(client.search.queries, hasLength(1));
    final sent = client.search.queries.single;
    expect(sent.query, 'angel');
    expect(sent.nearLat, closeTo(_rider.latitude, 1e-9));
    expect(sent.nearLon, closeTo(_rider.longitude, 1e-9));
  });

  testWidgets('without the rider\'s location it searches near where the map '
      'came to rest', (tester) async {
    await pumpApp(tester, client: client);
    await _openSearch(tester);
    await _search(tester, 'angel');
    // The map opens on central London and has not moved.
    expect(client.search.queries.last.nearLat, closeTo(51.5074, 1e-9));
    expect(client.search.queries.last.nearLon, closeTo(-0.1278, 1e-9));

    locator<SearchService>().mapCentre.value = const LatLng(51.6, -0.05);
    await _search(tester, 'angel ');
    await _search(tester, 'angel r');
    expect(client.search.queries.last.nearLat, 51.6);
    expect(client.search.queries.last.nearLon, -0.05);
  });

  testWidgets('results list the lines and the stops with their letter, '
      'direction and lines', (tester) async {
    await pumpApp(tester, client: client);
    await _openSearch(tester);

    await _search(tester, '73');
    expect(find.text('Route 73'), findsOneWidget);
    expect(find.text('Route 73A'), findsOneWidget);
    expect(find.text('Route 476'), findsNothing);
    expect(find.text('Angel Station'), findsNothing);

    await _search(tester, 'angel');
    expect(find.text('Angel Station'), findsOneWidget);
    expect(find.text('F'), findsOneWidget);
    expect(find.text('towards Oxford Circus'), findsOneWidget);
    expect(find.text('476'), findsOneWidget);
    expect(find.text('73'), findsOneWidget);
    expect(find.text('Angel Road'), findsOneWidget);
    expect(find.text('towards Edmonton'), findsOneWidget);
    expect(find.textContaining('Route'), findsNothing);

    await _search(tester, 'zzz');
    expect(find.textContaining('Nothing found for'), findsOneWidget);
  });

  for (final (name, text, choice, focus) in [
    (
      'choosing a line goes back to the map showing it outbound',
      '73',
      'Route 73A',
      const RouteFocus('73a', RouteDirection.outbound),
    ),
    (
      'choosing a stop goes back to the map showing it',
      'angel',
      'Angel Road',
      const StopFocus('490000008G'),
    ),
  ]) {
    testWidgets(name, (tester) async {
      await pumpApp(tester, client: client);
      await _openSearch(tester);
      await _search(tester, text);

      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();

      expect(find.byType(SearchView), findsNothing);
      expect(find.byType(MapView), findsOneWidget);
      expect(currentFocus(), focus);
    });
  }

  testWidgets('empty and too-short text are not searched for', (tester) async {
    await pumpApp(tester, client: client);
    await _openSearch(tester);
    expect(find.text('Type a route number or a stop name.'), findsOneWidget);

    await _search(tester, 'a');
    expect(find.text('Type at least 2 characters.'), findsOneWidget);

    await _search(tester, '  b ');
    expect(find.text('Type at least 2 characters.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(client.search.queries, isEmpty);

    await _search(tester, '');
    expect(find.text('Type a route number or a stop name.'), findsOneWidget);
  });

  testWidgets('a failed search says so and tries again on request', (
    tester,
  ) async {
    client.search.error = Exception('offline');
    await pumpApp(tester, client: client);
    await _openSearch(tester);

    await _search(tester, '73');
    expect(find.text('Couldn’t search just now.'), findsOneWidget);
    expect(find.text('Route 73'), findsNothing);

    client.search.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t search just now.'), findsNothing);
    expect(find.text('Route 73'), findsOneWidget);
    expect(client.search.queries, hasLength(2));
  });

  for (final (name, retryAfterSeconds, held) in [
    (
      'is held off until the wait the server asked for is over',
      5,
      const Duration(seconds: 5),
    ),
    (
      'asking for a day is held off for no more than the most the app waits',
      const Duration(days: 1).inSeconds,
      ApiService.maxHoldOff,
    ),
  ]) {
    testWidgets('a search the server turns away as busy shows the busy notice '
        'and the search failure, and $name', (tester) async {
      client.search.error = RateLimitedException(
        message: 'Slow down',
        retryAfterSeconds: retryAfterSeconds,
      );
      final clock = FakeClock();
      await pumpApp(tester, client: client, clock: clock);
      await _openSearch(tester);

      await _search(tester, '73');
      expect(tester.takeException(), isNull);
      expect(find.text(BusyNotice.text), findsOneWidget);
      expect(find.text('Couldn’t search just now.'), findsOneWidget);

      client.search.error = null;
      clock.advance(held - const Duration(seconds: 1));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(client.search.queries, hasLength(1));
      expect(find.text('Couldn’t search just now.'), findsOneWidget);

      clock.advance(const Duration(seconds: 1));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(client.search.queries, hasLength(2));
      expect(find.text('Route 73'), findsOneWidget);
    });
  }

  group('on a wide window', () {
    testWidgets('typing in the panel\'s field shows the results in the '
        'panel, not a page, and Esc shows Nearby again', (tester) async {
      await pumpApp(tester, client: client, size: _desktop);

      await _search(tester, 'angel');
      expect(find.byType(SearchView), findsNothing);
      expect(find.byType(NearbySheet), findsNothing);
      expect(find.byType(SearchResultsList), findsOneWidget);
      expect(find.text('towards Oxford Circus'), findsOneWidget);
      expect(find.text('towards Edmonton'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultsList), findsNothing);
      expect(find.byType(NearbySheet), findsOneWidget);
      expect(currentFocus(), const NearbyFocus());
    });

    testWidgets('back closes the panel\'s search before it leaves the map', (
      tester,
    ) async {
      await pumpApp(tester, client: client, size: _desktop);
      await _search(tester, '73');
      expect(find.byType(SearchResultsList), findsOneWidget);
      // The phone's keyboard put away: the field no longer has focus.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(find.byType(SearchResultsList), findsOneWidget);

      await pressBack(tester);

      expect(find.byType(SearchResultsList), findsNothing);
      expect(find.byType(NearbySheet), findsOneWidget);
      expect(find.byType(MapView), findsOneWidget);
    });

    testWidgets('choosing a stop in the panel opens it on the map', (
      tester,
    ) async {
      await pumpApp(tester, client: client, size: _desktop);
      await _search(tester, 'angel');

      await tester.tap(find.text('Angel Road'));
      await tester.pumpAndSettle();

      expect(find.byType(SearchView), findsNothing);
      expect(find.byType(SearchResultsList), findsNothing);
      expect(currentFocus(), const StopFocus('490000008G'));
    });

    testWidgets('Down moves through the results and Enter opens the one '
        'highlighted', (tester) async {
      await pumpApp(tester, client: client, size: _desktop);
      await _search(tester, '73');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(currentFocus(), const RouteFocus('73a', RouteDirection.outbound));
    });

    testWidgets('/ puts the typing in the panel\'s search field', (
      tester,
    ) async {
      await pumpApp(tester, client: client, size: _desktop);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.focusNode!.hasFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.pumpAndSettle();

      expect(field.focusNode!.hasFocus, isTrue);
      expect(find.byType(SearchResultsList), findsOneWidget);
      expect(find.text('Type a route number or a stop name.'), findsOneWidget);
    });
  });
}
