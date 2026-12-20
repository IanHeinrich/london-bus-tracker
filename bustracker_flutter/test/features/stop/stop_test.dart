import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/features/stop/widgets/mini_route_strip/mini_route_strip.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/busy_notice.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/stop_letter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/angel_station.dart';
import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/fake_location.dart';
import '../../helpers/frames.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

Finder _inRow(String plate, Finder finder) => find.descendant(
  of: find.byKey(ValueKey('arrival:$plate:trip-$plate')),
  matching: finder,
);

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    addAngelStation(client.network);
  });

  /// Starts the app and opens Angel Station, its sheet dragged up to show
  /// every row.
  Future<void> openStop(WidgetTester tester, {FakeLocation? location}) async {
    await pumpApp(tester, client: client, clock: clock, location: location);
    await openSheet(tester, const StopFocus(angel));
  }

  void seedArrivals() {
    final now = clock.now;
    client.arrivals.stops[angel] = [
      arrival(
        'LTZ1001',
        now,
        due: const Duration(seconds: 40),
        vehicle: liveBus(
          'LTZ1001',
          at: angelAt,
          recordedAt: now.subtract(const Duration(seconds: 25)),
        ),
        stopsAway: 1,
        metresAway: 300,
      ),
      arrival(
        'LTZ2002',
        now,
        lineId: '38',
        destination: 'Victoria',
        due: const Duration(minutes: 5),
        vehicle: liveBus(
          'LTZ2002',
          at: angelAt,
          recordedAt: now.subtract(const Duration(seconds: 10)),
          lineId: '38',
          flags: const [LiveVehicleFlag.endsEarly],
          endsAt: 'Islington Green',
        ),
        stopsAway: 4,
        metresAway: 1200,
      ),
      arrival(
        'LTZ3003',
        now,
        due: const Duration(minutes: 10),
        before: const Duration(minutes: 1),
        after: const Duration(minutes: 2),
      ),
    ];
  }

  testWidgets('a stop shows its name and direction, then each bus due '
      'soonest first under "Arriving here", with its line, when it is due, '
      'where it is going, GPS freshness, ends-early tag and how many stops '
      'away it is', (tester) async {
    seedArrivals();
    await openStop(tester);

    expect(find.byType(StopSheet), findsOneWidget);
    expect(find.text('Angel Station'), findsOneWidget);
    expect(find.text('towards Oxford Circus'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(StopSheet),
        matching: find.byWidgetPredicate(
          (widget) => widget is StopLetter && widget.letter == 'F',
        ),
      ),
      findsOneWidget,
    );

    expect(find.text('Arriving here'), findsOneWidget);
    expect(
      _top(tester, find.text('Arriving here')),
      lessThan(
        _top(
          tester,
          find.byKey(const ValueKey('arrival:LTZ1001:trip-LTZ1001')),
        ),
      ),
    );
    expect(_inRow('LTZ1001', find.text('to Oxford Circus')), findsOneWidget);
    expect(_inRow('LTZ1001', find.text('Oxford Circus')), findsNothing);
    expect(_inRow('LTZ1001', find.text('Due')), findsOneWidget);
    expect(_inRow('LTZ1001', find.text('GPS 25 s ago')), findsOneWidget);
    expect(_inRow('LTZ1001', find.text('1 stop away')), findsOneWidget);
    expect(_inRow('LTZ1001', find.byType(MiniRouteStrip)), findsOneWidget);
    expect(_inRow('LTZ1001', find.textContaining('Ends at')), findsNothing);

    expect(_inRow('LTZ2002', find.text('to Victoria')), findsOneWidget);
    // A range under a minute wide reads as one number.
    expect(_inRow('LTZ2002', find.text('5 min')), findsOneWidget);
    expect(_inRow('LTZ2002', find.text('GPS 10 s ago')), findsOneWidget);
    expect(
      _inRow('LTZ2002', find.text('Ends at Islington Green')),
      findsOneWidget,
    );
    expect(_inRow('LTZ2002', find.text('4 stops away')), findsOneWidget);

    expect(_inRow('LTZ3003', find.text('9–12 min')), findsOneWidget);
    expect(_inRow('LTZ3003', find.text('No live GPS')), findsOneWidget);
    expect(_inRow('LTZ3003', find.byType(MiniRouteStrip)), findsNothing);
    // Without a stop count the destination is the title, shown once.
    expect(_inRow('LTZ3003', find.text('to Oxford Circus')), findsOneWidget);

    final rows = find.byType(ArrivalRow);
    expect(
      tester.widgetList<ArrivalRow>(rows).map((row) => row.arrival.plate),
      ['LTZ1001', 'LTZ2002', 'LTZ3003'],
    );
    expect(client.arrivals.stopRequests, [angel]);
  });

  testWidgets('the GPS age ticks each second and turns amber past 90 s, '
      'and arrivals are asked for again every 30 s', (tester) async {
    // Long enough on one stream to need the server's heartbeats.
    client.live.heartbeat = true;
    seedArrivals();
    await openStop(tester);
    expect(_inRow('LTZ1001', find.text('GPS 25 s ago')), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 5), step: second);
    expect(_inRow('LTZ1001', find.text('GPS 30 s ago')), findsOneWidget);
    expect(client.arrivals.stopRequests, hasLength(1));

    await advance(tester, clock, const Duration(seconds: 26), step: second);
    expect(client.arrivals.stopRequests, hasLength(2));
    // The new answer's server time carries the same age on.
    expect(_inRow('LTZ1001', find.text('GPS 56 s ago')), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 34), step: second);
    final fresh = tester.widget<Text>(
      _inRow('LTZ1001', find.text('GPS 90 s ago')),
    );
    final palette = tester.element(find.byType(StopSheet)).palette;
    expect(fresh.style!.color, palette.muted);

    await advance(tester, clock, const Duration(seconds: 1), step: second);
    final stale = tester.widget<Text>(
      _inRow('LTZ1001', find.text('GPS 1 min ago')),
    );
    expect(stale.style!.color, palette.amber);
    expect(client.arrivals.stopRequests, hasLength(3));
  });

  testWidgets('the arrival times count down between answers', (tester) async {
    client.arrivals.stops[angel] = [
      arrival(
        'LTZ1001',
        clock.now,
        due: const Duration(minutes: 1, seconds: 20),
        before: const Duration(seconds: 10),
        after: const Duration(seconds: 10),
      ),
    ];
    await openStop(tester);
    expect(_inRow('LTZ1001', find.text('1 min')), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 25), step: second);
    expect(_inRow('LTZ1001', find.text('Due')), findsOneWidget);
    expect(client.arrivals.stopRequests, hasLength(1));
  });

  testWidgets('while the live stream reconnects the GPS age holds and says '
      'so', (tester) async {
    seedArrivals();
    await openStop(tester);
    await advance(tester, clock, const Duration(seconds: 2), step: second);
    expect(_inRow('LTZ1001', find.text('GPS 27 s ago')), findsOneWidget);

    client.live.latest.fail(Exception('dropped'));
    await tester.pump();
    await tester.pump();
    const held = 'GPS 27 s ago · Reconnecting…';
    expect(_inRow('LTZ1001', find.text(held)), findsOneWidget);

    await advance(tester, clock, const Duration(seconds: 5), step: second);
    expect(_inRow('LTZ1001', find.text(held)), findsOneWidget);
  });

  testWidgets('the route chips filter the arrivals to one line', (
    tester,
  ) async {
    seedArrivals();
    await openStop(tester);
    expect(find.byType(ArrivalRow), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('line-filter:38')));
    await tester.pump();
    expect(
      tester
          .widgetList<ArrivalRow>(find.byType(ArrivalRow))
          .map((row) => row.arrival.plate),
      ['LTZ2002'],
    );

    await tester.tap(find.byKey(const ValueKey('line-filter:73')));
    await tester.pump();
    expect(
      tester
          .widgetList<ArrivalRow>(find.byType(ArrivalRow))
          .map((row) => row.arrival.plate),
      ['LTZ1001', 'LTZ3003'],
    );

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pump();
    expect(find.byType(ArrivalRow), findsNWidgets(3));
  });

  testWidgets('arrivals are not asked for in the background, and are asked '
      'for at once on coming back', (tester) async {
    seedArrivals();
    await moveLifecycle(tester, AppLifecycleState.resumed);
    await openStop(tester);
    expect(client.arrivals.stopRequests, hasLength(1));

    await moveLifecycle(tester, AppLifecycleState.paused);
    await advance(tester, clock, const Duration(minutes: 2), step: second);
    expect(client.arrivals.stopRequests, hasLength(1));

    await moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(client.arrivals.stopRequests, hasLength(2));

    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(client.arrivals.stopRequests, hasLength(3));
  });

  testWidgets('a row opens its bus from this stop, and its badge opens the '
      'route', (tester) async {
    seedArrivals();
    await openStop(tester);

    await tester.tap(_inRow('LTZ1001', find.text('to Oxford Circus')));
    await tester.pump();
    expect(currentFocus(), const BusFocus('LTZ1001', fromStop: angel));

    focusService().pop();
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(_inRow('LTZ2002', find.byType(LineBadge)));
    await tester.pumpAndSettle();
    await tester.tap(_inRow('LTZ2002', find.byType(LineBadge)));
    await tester.pump();
    expect(currentFocus(), const RouteFocus('38', RouteDirection.outbound));
  });

  testWidgets('with no arrival times to show, the stop says so plainly, and '
      'shows them once they come', (tester) async {
    seedArrivals();
    client.arrivals.error = ArrivalsUnavailableException(message: 'TfL down');
    await openStop(tester);

    expect(
      find.text('Arrival times aren’t available right now.'),
      findsOneWidget,
    );
    expect(find.byType(ArrivalRow), findsNothing);

    client.arrivals.error = null;
    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(
      find.text('Arrival times aren’t available right now.'),
      findsNothing,
    );
    expect(find.byType(ArrivalRow), findsNWidgets(3));
  });

  for (final (name, rider, header, walk) in [
    (
      'with the rider\'s location known, the header says about how long the '
          'walk is',
      // 400 m north of the stop: 400 m × 1.3 at 80 m a minute is 6.5 min.
      north(angelAt, 400),
      'towards Oxford Circus · 7 min walk',
      findsOneWidget,
    ),
    (
      'without the rider\'s location there is no walk time',
      null,
      'towards Oxford Circus',
      findsNothing,
    ),
  ]) {
    testWidgets(name, (tester) async {
      await openStop(tester, location: FakeLocation(position: rider));

      expect(find.text(header), findsOneWidget);
      expect(find.textContaining('min walk'), walk);
    });
  }

  testWidgets('a stop that failed to load is asked for again with the next '
      'arrivals, filling the header in place', (tester) async {
    seedArrivals();
    client.network.error = Exception('network down');
    await openStop(tester);
    expect(find.text('Bus stop'), findsOneWidget);
    expect(find.text('Angel Station'), findsNothing);

    client.network.error = null;
    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(find.text('Angel Station'), findsOneWidget);
    expect(find.text('towards Oxford Circus'), findsOneWidget);
    expect(currentFocus(), const StopFocus(angel));
  });

  testWidgets('arrivals the server turns away as busy show the busy '
      'notice, are not asked for until it said to wait, and come back '
      'after', (tester) async {
    seedArrivals();
    client.arrivals.error = RateLimitedException(
      message: 'Slow down',
      retryAfterSeconds: 40,
    );
    await openStop(tester);

    expect(tester.takeException(), isNull);
    expect(find.text(BusyNotice.text), findsOneWidget);
    expect(find.byType(ArrivalRow), findsNothing);
    final asked = client.arrivals.stopRequests.length;

    client.arrivals.error = null;
    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(client.arrivals.stopRequests, hasLength(asked));
    expect(find.byType(ArrivalRow), findsNothing);

    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(find.byType(ArrivalRow), findsNWidgets(3));
  });
}
