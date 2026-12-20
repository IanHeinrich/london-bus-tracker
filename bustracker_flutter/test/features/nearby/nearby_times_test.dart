import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/device_favourites.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/pump_app.dart';

/// A desktop browser window: the wide layout.
const _desktop = Size(1200, 900);

/// A bus on [lineId] due [due] after [now], its range narrower than a
/// minute so its time is one number.
StopArrival _arrival(
  String plate,
  DateTime now,
  Duration due, {
  String lineId = '38',
}) => arrival(
  plate,
  now,
  due: due,
  lineId: lineId,
  destination: 'Victoria',
  before: const Duration(seconds: 10),
  after: const Duration(seconds: 10),
);

/// [finder] in the Nearby list's row for [naptanId].
Finder _inRow(String naptanId, Finder finder) => find.descendant(
  of: find.byKey(NearbySheet.rowKey(naptanId)),
  matching: finder,
);

/// [finder] in the "Your stops" row for [naptanId].
Finder _inFavourite(String naptanId, Finder finder) => find.descendant(
  of: find.byKey(NearbySheet.favouriteRowKey(naptanId)),
  matching: finder,
);

/// Any time a row shows, such as "3 min" or "Due".
final _anyTime = find.byWidgetPredicate(
  (widget) =>
      widget is Text &&
      RegExp(r'^(\d+(–\d+)? min|Due)$').hasMatch(widget.data ?? ''),
);

/// The batch the first call asks for: the favourite and both stops near
/// the map's first centre, in id order.
const _first = ['angel', 'charing', 'strand'];

/// Where the rider starts in the tests that move them: nearer Strand.
const _nearStrand = LatLng(51.5070, -0.1270);

/// Where the rider moves to: nearer Charing Cross, with both stops still
/// within reach.
const _nearCharing = LatLng(51.5100, -0.1250);

double _top(WidgetTester tester, String naptanId) =>
    tester.getTopLeft(find.byKey(NearbySheet.rowKey(naptanId))).dy;

void main() {
  late FakeClient client;
  late DeviceFavourites favourites;
  late FakeClock clock;

  setUp(() async {
    client = FakeClient();
    clock = FakeClock();
    client.network
      ..addStop(
        'strand',
        'Strand',
        lat: 51.5080,
        lon: -0.1270,
        letter: 'S',
        lines: ['38'],
      )
      ..addStop(
        'charing',
        'Charing Cross',
        lat: 51.5090,
        lon: -0.1250,
        letter: 'C',
        lines: ['73'],
      )
      // A favourite well away from the map's first centre.
      ..addStop(
        'angel',
        'Angel Station',
        lat: 51.5320,
        lon: -0.1060,
        letter: 'F',
        towards: 'Oxford Circus',
        lines: ['476'],
      );
    favourites = DeviceFavourites(client.network)..addStop('angel');
    final now = clock.now;
    client.arrivals.stops['strand'] = [
      _arrival('A1', now, const Duration(minutes: 2)),
      _arrival('A2', now, const Duration(minutes: 6)),
      _arrival('A3', now, const Duration(minutes: 9)),
      _arrival('A4', now, const Duration(minutes: 14)),
    ];
    client.arrivals.stops['angel'] = [
      _arrival('F1', now, const Duration(minutes: 4), lineId: '476'),
    ];
  });

  /// Starts the app with the favourite stored, by default on a wide window.
  Future<void> start(
    WidgetTester tester, {
    Size size = _desktop,
    FakeLocation? location,
    FakeRandom? random,
  }) => pumpApp(
    tester,
    client: client,
    clock: clock,
    preferences: favourites.preferences,
    size: size,
    location: location,
    random: random,
  );

  testWidgets('on a wide window one call brings the next buses for the '
      'favourite stops, on a "Your stops" board, and the stops nearby', (
    tester,
  ) async {
    await start(tester);

    expect(client.arrivals.batchRequests, [_first]);
    expect(client.arrivals.stopRequests, isEmpty);

    expect(find.text(NearbySheet.yourStops), findsOneWidget);
    expect(find.byType(ActionChip), findsNothing);
    expect(_inFavourite('angel', find.text('Angel Station')), findsOneWidget);
    expect(_inFavourite('angel', find.text('476')), findsOneWidget);
    expect(_inFavourite('angel', find.text('4 min')), findsOneWidget);

    expect(_inRow('strand', find.text('2 min')), findsOneWidget);
    expect(_inRow('strand', find.text('6 min')), findsOneWidget);
    expect(_inRow('strand', find.text('9 min')), findsOneWidget);
    expect(_inRow('strand', find.text('14 min')), findsNothing);
    expect(_inRow('charing', find.text('No buses due')), findsOneWidget);

    await tester.tap(find.byKey(NearbySheet.favouriteRowKey('angel')));
    await tester.pumpAndSettle();
    expect(currentFocus(), const StopFocus('angel'));
  });

  testWidgets('a stop whose times are unavailable keeps a plain row', (
    tester,
  ) async {
    client.arrivals.unavailable.add('strand');
    await start(tester);

    expect(_inRow('strand', find.text('38')), findsOneWidget);
    expect(_inRow('strand', _anyTime), findsNothing);
    expect(_inRow('strand', find.text('No buses due')), findsNothing);
    expect(_inFavourite('angel', find.text('4 min')), findsOneWidget);
  });

  testWidgets('a server without the batched call leaves every row plain, '
      'with no error shown, and is asked again only after 5 min', (
    tester,
  ) async {
    client.arrivals.batchError = ServerpodClientBadRequest(
      'Method not found in endpoint',
    );
    await start(tester);

    expect(client.arrivals.batchRequests, hasLength(1));
    expect(find.text('Strand'), findsOneWidget);
    expect(find.text('Angel Station'), findsOneWidget);
    expect(_anyTime, findsNothing);
    expect(find.textContaining('available'), findsNothing);
    expect(tester.takeException(), isNull);

    const poll = Duration(seconds: 30);
    await advance(tester, clock, poll * 9, step: poll);
    expect(client.arrivals.batchRequests, hasLength(1));

    client.arrivals.batchError = null;
    await advance(tester, clock, poll, step: poll);
    expect(client.arrivals.batchRequests, hasLength(2));
    expect(_inFavourite('angel', _anyTime), findsOneWidget);
  });

  testWidgets('a phone keeps the plain rows and favourite chips, and asks '
      'for no times', (tester) async {
    await start(tester, size: const Size(400, 800));
    await tester.pump(const Duration(seconds: 31));

    expect(find.text('Strand'), findsOneWidget);
    expect(
      find.widgetWithText(ActionChip, 'Angel Station (F)'),
      findsOneWidget,
    );
    expect(find.text(NearbySheet.yourStops), findsNothing);
    expect(_anyTime, findsNothing);
    expect(client.arrivals.batchRequests, isEmpty);
  });

  testWidgets('a stop that had times goes plain when a later answer has '
      'none for it', (tester) async {
    await start(tester);
    expect(_inRow('strand', find.text('2 min')), findsOneWidget);

    client.arrivals.unavailable.add('strand');
    await advance(tester, clock, const Duration(seconds: 31), step: second);

    expect(client.arrivals.batchRequests, hasLength(2));
    expect(_inRow('strand', _anyTime), findsNothing);
    expect(_inFavourite('angel', _anyTime), findsOneWidget);
  });

  /// Starts the app on a wide window with the server asking for
  /// [refreshSeconds] between polls and the spread at [spread].
  Future<void> startPaced(
    WidgetTester tester, {
    required int refreshSeconds,
    double spread = 0.5,
  }) async {
    client.arrivals
      ..refreshSeconds = refreshSeconds
      ..batchRequests.clear();
    await start(tester, random: FakeRandom(spread));
    expect(client.arrivals.batchRequests, hasLength(1));
  }

  // The polls run on the test's timers, a few seconds ahead of the device
  // clock after start-up, so each check leaves a few seconds' slack.
  for (final (name, refreshSeconds, spread, quiet, then) in [
    (
      'the app follows the server\'s pace: asked for 90 s, it asks nothing '
          'at 60 s and again at 90 s',
      90,
      0.5,
      60,
      30,
    ),
    (
      'the spread at its least polls no sooner than 10 % before the '
          'server\'s pace',
      90,
      0.0,
      76,
      6,
    ),
    (
      'the spread at its most polls no later than 10 % after the server\'s '
          'pace',
      90,
      0.999,
      94,
      6,
    ),
    (
      'at the 30 s floor the spread never polls sooner than 30 s',
      30,
      0.0,
      25,
      6,
    ),
    ('a pace over 120 s is held to 120 s', 600, 0.5, 115, 6),
    ('a pace under 30 s is held to 30 s', 5, 0.5, 25, 6),
  ]) {
    testWidgets(name, (tester) async {
      await startPaced(tester, refreshSeconds: refreshSeconds, spread: spread);

      await advance(tester, clock, Duration(seconds: quiet), step: second);
      expect(client.arrivals.batchRequests, hasLength(1));
      await advance(tester, clock, Duration(seconds: then), step: second);
      expect(client.arrivals.batchRequests, hasLength(2));
    });
  }

  testWidgets('the times are asked for every 30 s while the panel is open, '
      'not while it is collapsed, and at once when it opens with them '
      'old', (tester) async {
    await start(tester);
    expect(client.arrivals.batchRequests, hasLength(1));

    await advance(tester, clock, const Duration(seconds: 31), step: second);
    expect(client.arrivals.batchRequests, hasLength(2));

    await tester.tap(find.byTooltip('Hide panel'));
    await tester.pumpAndSettle();
    await advance(tester, clock, const Duration(minutes: 2), step: second);
    expect(client.arrivals.batchRequests, hasLength(2));

    await tester.tap(find.byTooltip('Show panel'));
    await tester.pumpAndSettle();
    expect(client.arrivals.batchRequests, hasLength(3));
    expect(_inFavourite('angel', _anyTime), findsOneWidget);
  });

  testWidgets('no times are asked for while the search\'s results cover '
      'Nearby; opening and closing the search quickly asks for nothing more '
      'while the times are fresh', (tester) async {
    await start(tester);
    expect(client.arrivals.batchRequests, hasLength(1));

    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await advance(tester, clock, const Duration(seconds: 1), step: second);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await advance(tester, clock, const Duration(seconds: 1), step: second);
    }
    expect(find.byKey(NearbySheet.rowKey('strand')), findsOneWidget);
    expect(client.arrivals.batchRequests, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
    await advance(tester, clock, const Duration(minutes: 2), step: second);
    expect(find.byKey(NearbySheet.rowKey('strand')), findsNothing);
    expect(client.arrivals.batchRequests, hasLength(1));

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await advance(tester, clock, const Duration(seconds: 1), step: second);
    expect(client.arrivals.batchRequests, hasLength(2));
  });

  testWidgets('a stop opened in one column ends the polling of Nearby\'s '
      'times', (tester) async {
    await start(tester);
    expect(client.arrivals.batchRequests, hasLength(1));

    await tester.tap(find.byKey(NearbySheet.rowKey('strand')));
    await tester.pumpAndSettle();
    expect(find.byType(StopSheet), findsOneWidget);
    expect(find.byType(NearbySheet), findsNothing);

    await advance(tester, clock, const Duration(minutes: 2), step: second);
    expect(client.arrivals.batchRequests, hasLength(1));
    expect(client.arrivals.stopRequests, isNotEmpty);
  });

  testWidgets('the list re-sorting as the rider moves asks for nothing '
      'more', (tester) async {
    final location = FakeLocation(position: _nearStrand);
    await start(tester, location: location);
    expect(client.arrivals.batchRequests, [_first]);
    expect(_top(tester, 'strand'), lessThan(_top(tester, 'charing')));

    location.moveTo(_nearCharing);
    await tester.pumpAndSettle();
    await advance(tester, clock, const Duration(seconds: 5), step: second);

    expect(_top(tester, 'charing'), lessThan(_top(tester, 'strand')));
    expect(client.arrivals.batchRequests, [_first]);
    expect(_inRow('strand', find.text('2 min')), findsOneWidget);
  });

  testWidgets('a stop the moving rider brings into the list is asked for '
      'once on its own, and the 30 s cadence holds', (tester) async {
    client.network.addStop(
      'north',
      'Northern Stop',
      lat: 51.5170,
      lon: -0.1270,
      lines: ['24'],
    );
    client.arrivals.stops['north'] = [
      _arrival('N1', clock.now, const Duration(minutes: 7), lineId: '24'),
    ];
    final location = FakeLocation(position: _nearStrand);
    await start(tester, location: location);
    expect(client.arrivals.batchRequests, [_first]);
    expect(find.byKey(NearbySheet.rowKey('north')), findsNothing);

    await advance(tester, clock, const Duration(seconds: 10), step: second);
    location.moveTo(_nearCharing);
    await tester.pumpAndSettle();
    await advance(tester, clock, const Duration(seconds: 5), step: second);

    expect(client.arrivals.batchRequests, [
      _first,
      ['north'],
    ]);
    expect(_inRow('north', find.text('7 min')), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 16), step: second);
    expect(client.arrivals.batchRequests, [
      _first,
      ['north'],
      ['angel', 'charing', 'north', 'strand'],
    ]);
  });

  testWidgets('the times count down between answers', (tester) async {
    client.arrivals.stops['strand'] = [
      _arrival('C1', clock.now, const Duration(minutes: 1, seconds: 20)),
      _arrival('C2', clock.now, const Duration(minutes: 6)),
    ];
    await start(tester);
    expect(_inRow('strand', find.text('1 min')), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 25), step: second);

    expect(_inRow('strand', find.text('Due')), findsOneWidget);
    expect(client.arrivals.batchRequests, hasLength(1));
  });

  testWidgets('while the calls keep failing the times hold where they got '
      'to after two missed polls', (tester) async {
    await start(tester);
    expect(_inRow('strand', find.text('9 min')), findsOneWidget);

    client.arrivals.batchError = ServerpodClientInternalServerError();
    await advance(tester, clock, const Duration(minutes: 3), step: second);

    expect(client.arrivals.batchRequests.length, greaterThan(3));
    expect(_inRow('strand', find.text('8 min')), findsOneWidget);
    expect(_inRow('strand', find.text('6 min')), findsNothing);
  });
}
