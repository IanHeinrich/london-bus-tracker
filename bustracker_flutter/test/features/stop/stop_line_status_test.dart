import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/line_status_notice.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/angel_station.dart';
import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/lifecycle.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  late FakeClient client;
  late FakeClock clock;

  const reason =
      'Buses are diverted via Liverpool Road because of roadworks at '
      'Angel, and do not serve Islington High Street.';

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    addAngelStation(client.network);
    client.arrivals.stops[angel] = [
      arrival('LTZ1001', clock.now, due: const Duration(minutes: 2)),
      arrival(
        'LTZ2002',
        clock.now,
        lineId: '38',
        due: const Duration(minutes: 5),
      ),
    ];
  });

  /// Starts the app and opens Angel Station, its sheet dragged up to show
  /// every row.
  Future<void> openStop(WidgetTester tester) async {
    await pumpApp(tester, client: client, clock: clock);
    await openSheet(tester, const StopFocus(angel));
  }

  testWidgets('a disrupted line shows one notice under the chips, '
      'collapsed to a line until tapped, and following the filter', (
    tester,
  ) async {
    client.lineStatus.held
      ..add(
        lineDisruption(
          '73',
          reason: reason,
          diverted: true,
          validTo: DateTime.utc(2026, 12, 15, 18),
        ),
      )
      ..add(lineDisruption('n73', reason: 'Not at this stop.'));
    await openStop(tester);

    expect(client.lineStatus.requests.last, ['38', '73']);
    final notice = find.byKey(LineStatusNotice.keyFor('73'));
    expect(notice, findsOneWidget);
    expect(find.byType(LineStatusNotice), findsOneWidget);
    expect(
      find.descendant(
        of: notice,
        matching: find.text('73 · Diverted: $reason'),
      ),
      findsOneWidget,
    );
    expect(
      _top(tester, notice),
      greaterThan(_top(tester, find.byKey(const ValueKey('line-filter:73')))),
    );
    expect(
      _top(tester, notice),
      lessThan(_top(tester, find.text(StopSheet.arrivingHere))),
    );
    expect(find.text('Until 15 Dec'), findsNothing);

    await tester.tap(notice);
    await tester.pump();
    expect(find.text('Until 15 Dec'), findsOneWidget);
    await tester.tap(notice);
    await tester.pump();
    expect(find.text('Until 15 Dec'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('line-filter:38')));
    await tester.pump();
    expect(notice, findsNothing);

    await tester.tap(find.byKey(const ValueKey('line-filter:73')));
    await tester.pump();
    expect(notice, findsOneWidget);
  });

  for (final (name, fail) in [
    ('a failure', (FakeClient c) => c.lineStatus.error = Exception('down')),
    ('no answer', (FakeClient c) => c.lineStatus.unavailable = true),
  ]) {
    testWidgets('$name shows no notice', (tester) async {
      client.lineStatus.held.add(lineDisruption('73', reason: reason));
      fail(client);
      await openStop(tester);

      expect(client.lineStatus.requests, isNotEmpty);
      expect(tester.takeException(), isNull);
      expect(find.byType(LineStatusNotice), findsNothing);
      expect(find.byType(ArrivalRow), findsNWidgets(2));
    });
  }

  testWidgets('line status is asked for again every 5 min, not while the app '
      'is hidden, and at once on coming back', (tester) async {
    await openStop(tester);
    final asked = client.lineStatus.requests.length;
    expect(asked, greaterThan(0));
    expect(find.byType(LineStatusNotice), findsNothing);

    client.lineStatus.held.add(lineDisruption('38', reason: reason));
    await advance(tester, clock, const Duration(minutes: 5), step: second);
    expect(client.lineStatus.requests, hasLength(asked + 1));
    expect(find.byKey(LineStatusNotice.keyFor('38')), findsOneWidget);

    await setPageVisible(tester, visible: false);
    await advance(tester, clock, const Duration(minutes: 11), step: second);
    expect(client.lineStatus.requests, hasLength(asked + 1));

    await setPageVisible(tester, visible: true);
    await tester.pump();
    expect(client.lineStatus.requests, hasLength(asked + 2));
  });

  testWidgets('a line dropping out of one arrivals answer and coming back '
      'neither hides another line\'s notice nor asks again', (tester) async {
    final now = clock.now;
    final night = arrival(
      'LTZ9009',
      now,
      lineId: 'n73',
      due: const Duration(minutes: 7),
    );
    final usual = [...client.arrivals.stops[angel]!];
    client.arrivals.stops[angel] = [...usual, night];
    client.lineStatus.held.add(lineDisruption('73', reason: reason));
    await openStop(tester);
    final notice = find.byKey(LineStatusNotice.keyFor('73'));
    expect(notice, findsOneWidget);
    expect(client.lineStatus.requests.last, ['38', '73', 'n73']);
    final asked = client.lineStatus.requests.length;

    client.arrivals.stops[angel] = usual;
    for (var i = 0; i < 30; i++) {
      await advance(tester, clock, second);
      expect(notice, findsOneWidget);
    }
    expect(find.byType(ArrivalRow), findsNWidgets(2));

    client.arrivals.stops[angel] = [...usual, night];
    for (var i = 0; i < 30; i++) {
      await advance(tester, clock, second);
      expect(notice, findsOneWidget);
    }
    expect(find.byType(ArrivalRow), findsNWidgets(3));
    expect(client.lineStatus.requests, hasLength(asked));
  });

  testWidgets('a new line keeps the notices shown until it is answered '
      'for', (tester) async {
    client.lineStatus.held.add(lineDisruption('73', reason: reason));
    await openStop(tester);
    final notice = find.byKey(LineStatusNotice.keyFor('73'));
    expect(notice, findsOneWidget);
    final asked = client.lineStatus.requests.length;

    client.lineStatus.error = Exception('down');
    client.arrivals.stops[angel] = [
      ...client.arrivals.stops[angel]!,
      arrival(
        'LTZ9009',
        clock.now,
        lineId: 'n73',
        due: const Duration(minutes: 7),
      ),
    ];
    await advance(tester, clock, const Duration(seconds: 30), step: second);
    expect(find.byType(ArrivalRow), findsNWidgets(3));
    expect(client.lineStatus.requests, hasLength(asked + 1));
    expect(client.lineStatus.requests.last, ['38', '73', 'n73']);
    expect(notice, findsOneWidget);

    client.lineStatus.error = null;
    client.lineStatus.held.add(lineDisruption('n73', reason: 'Diverted.'));
    await advance(tester, clock, const Duration(minutes: 5), step: second);
    expect(notice, findsOneWidget);
    expect(find.byKey(LineStatusNotice.keyFor('n73')), findsOneWidget);
  });

  testWidgets('line status is no longer asked for once the stop is closed', (
    tester,
  ) async {
    await openStop(tester);
    final asked = client.lineStatus.requests.length;

    focusService().pop();
    await tester.pump();
    await advance(tester, clock, const Duration(minutes: 6), step: second);
    expect(client.lineStatus.requests, hasLength(asked));
  });
}
