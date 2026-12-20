import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/route_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/line_status_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

/// [s] metres due north along the line from its first stop.
LatLng _along(double s) => north(const LatLng(51.40, -0.11), s);

/// Five stops 3 km apart along a 12 km line running due north.
final _stops = {
  for (final (i, id) in ['a', 'b', 'c', 'd', 'e'].indexed) id: _along(i * 3000),
};

LiveVehicle _bus(
  String plate,
  double s, {
  required FakeClock clock,
  double? v,
  DateTime? stuckSince,
}) => liveBus(
  plate,
  at: _along(s),
  recordedAt: clock.now,
  s: s,
  v: v,
  stuckSince: stuckSince,
);

double _top(WidgetTester tester, Key key) =>
    tester.getTopLeft(find.byKey(key)).dy;

void _expectInOrder(WidgetTester tester, List<Key> keys) {
  for (var i = 1; i < keys.length; i++) {
    expect(
      _top(tester, keys[i - 1]),
      lessThan(_top(tester, keys[i])),
      reason: '${keys[i - 1]} above ${keys[i]}',
    );
  }
}

/// The text of the gap label between [behind] and [ahead].
String? _gapText(WidgetTester tester, String behind, String ahead) {
  final label = find.descendant(
    of: find.byKey(SpacingStrip.gapKey(behind, ahead)),
    matching: find.byType(Text),
  );
  if (label.evaluate().isEmpty) return null;
  return tester.widget<Text>(label).data;
}

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    client.network
      ..addLine('73')
      ..addRoute('73', [_along(-500), _along(13000)], stops: _stops);
  });

  Future<void> openRoute(WidgetTester tester) async {
    await pumpApp(tester, client: client, clock: clock);
    await openSheet(tester, const RouteFocus('73', RouteDirection.outbound));
  }

  testWidgets('the header sums up the spacing, and the strip labels each '
      'gap halfway between its buses, the long one in amber, with the '
      'bunched pair marked together', (tester) async {
    client.live.lines['73'] = [
      _bus('A', 1000, clock: clock),
      _bus('B', 1150, clock: clock),
      _bus('C', 2650, clock: clock),
      _bus('D', 6800, clock: clock),
    ];
    await openRoute(tester);

    expect(
      find.text('4 buses running · 2 bunched · largest gap 16 min'),
      findsOneWidget,
    );

    // At 15 km/h with no speeds reported: 1.5 km is 6 min and 4.15 km 16.6
    // min, rounded down here as in the header.
    expect(_gapText(tester, 'B', 'C'), '6 min');
    expect(_gapText(tester, 'C', 'D'), '16 min gap');
    final palette = tester.element(find.byType(RouteSheet)).palette;
    expect(
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(SpacingStrip.gapKey('C', 'D')),
              matching: find.byType(Text),
            ),
          )
          .style
          ?.color,
      palette.amber,
    );
    // The pair 150 m apart has no room for a label of its own.
    expect(find.byKey(SpacingStrip.gapKey('A', 'B')), findsNothing);

    _expectInOrder(tester, [
      SpacingStrip.stopKey('a'),
      SpacingStrip.busKey('A'),
      SpacingStrip.busKey('B'),
      SpacingStrip.gapKey('B', 'C'),
      SpacingStrip.busKey('C'),
      SpacingStrip.stopKey('b'),
      SpacingStrip.gapKey('C', 'D'),
      SpacingStrip.stopKey('c'),
      SpacingStrip.busKey('D'),
      SpacingStrip.stopKey('d'),
    ]);

    for (final plate in ['A', 'B']) {
      expect(
        find.descendant(
          of: find.byKey(SpacingStrip.busKey(plate)),
          matching: find.byKey(SpacingStrip.bunchKey(plate)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(SpacingStrip.bunchKey(plate)),
          matching: find.text('Together'),
        ),
        findsOneWidget,
      );
    }
    expect(find.byKey(SpacingStrip.bunchKey('C')), findsNothing);
    expect(find.byKey(SpacingStrip.bunchKey('D')), findsNothing);
  });

  testWidgets('a stuck bus is drawn amber with "Stuck" beside it, and is '
      'not bunched with the bus just behind it', (tester) async {
    client.live.lines['73'] = [
      _bus(
        'E',
        5100,
        clock: clock,
        stuckSince: clock.now.subtract(const Duration(minutes: 4)),
      ),
      _bus('F', 5000, clock: clock),
      _bus('G', 6500, clock: clock),
    ];
    await openRoute(tester);

    expect(find.text('3 buses running'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(SpacingStrip.busKey('E')),
        matching: find.byKey(SpacingStrip.stuckKey('E')),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<Text>(find.byKey(SpacingStrip.stuckKey('E'))).data,
      'Stuck',
    );
    final palette = tester.element(find.byType(RouteSheet)).palette;
    expect(stripPillFill(tester, 'E', '73'), palette.amber);
    expect(stripPillFill(tester, 'F', '73'), isNot(palette.amber));
    expect(find.byKey(SpacingStrip.stuckKey('F')), findsNothing);
    expect(find.byKey(SpacingStrip.bunchKey('E')), findsNothing);
    expect(find.byKey(SpacingStrip.bunchKey('F')), findsNothing);
  });

  // Each bus is its distance along the line in metres and its speed in m/s.
  for (final (name, buses, gap) in [
    (
      'with fewer than three speeds reported a gap is timed at 15 km/h',
      [(1000.0, 8.0), (2500.0, 8.0), (7000.0, null)],
      '6 min',
    ),
    (
      'with three speeds reported a gap is timed at their median',
      [(1000.0, 8.0), (2500.0, 8.0), (7000.0, 8.0)],
      '3 min',
    ),
    (
      'buses resting at a stand, reporting no speed, do not slow the line\'s '
          'speed',
      // The moving buses' median is 6 m/s; with the two at the stand it
      // would be 4 m/s.
      [
        (1000.0, 4.0),
        (2500.0, 6.0),
        (4000.0, 8.0),
        (11800.0, 0.0),
        (11900.0, 0.0),
      ],
      '4 min',
    ),
    (
      'a gap is timed in whole minutes rounded down, so it never reads longer '
          'than it is',
      // 1.7 km at 15 km/h is 6.8 min.
      [(1000.0, null), (2700.0, null)],
      '6 min',
    ),
  ]) {
    testWidgets(name, (tester) async {
      client.live.lines['73'] = [
        for (final (i, (s, v)) in buses.indexed)
          _bus('LTZ$i', s, clock: clock, v: v),
      ];
      await openRoute(tester);

      expect(_gapText(tester, 'LTZ0', 'LTZ1'), gap);
    });
  }

  testWidgets('a stop the shape does not pass still counts as a row, so the '
      'buses and gaps after it stay between the right stops', (
    tester,
  ) async {
    final routes = client.network.routeStopLists;
    const key = ('73', RouteDirection.outbound);
    routes[key] = routes[key]!.copyWith(
      stopS: [0, null, 6000, 9000, 12000],
    );
    client.live.lines['73'] = [
      _bus('A', 6600, clock: clock),
      _bus('B', 10000, clock: clock),
    ];
    await openRoute(tester);

    _expectInOrder(tester, [
      SpacingStrip.stopKey('b'),
      SpacingStrip.stopKey('c'),
      SpacingStrip.busKey('A'),
      SpacingStrip.gapKey('A', 'B'),
      SpacingStrip.stopKey('d'),
      SpacingStrip.busKey('B'),
      SpacingStrip.stopKey('e'),
    ]);
  });

  testWidgets('a disruption on the line shows as a banner under the header '
      'while the sheet is open, and the watch ends with the sheet', (
    tester,
  ) async {
    client.live.lines['73'] = [_bus('A', 1000, clock: clock)];
    client.lineStatus.held.addAll([
      lineDisruption(
        '73',
        reason: 'Buses are diverted via Essex Road',
        diverted: true,
      ),
      lineDisruption('38', reason: 'Roadworks at Angel'),
    ]);
    await openRoute(tester);

    expect(client.lineStatus.requests, [
      ['73'],
    ]);
    final notice = find.byKey(LineStatusNotice.keyFor('73'));
    expect(notice, findsOneWidget);
    expect(
      find.descendant(
        of: notice,
        matching: find.text('73 · Diverted: Buses are diverted via Essex Road'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(LineStatusNotice.keyFor('38')), findsNothing);
    expect(
      _top(tester, LineStatusNotice.keyFor('73')),
      greaterThan(tester.getBottomLeft(find.text('Route 73')).dy),
    );
    expect(
      _top(tester, LineStatusNotice.keyFor('73')),
      lessThan(_top(tester, SpacingStrip.stopKey('a'))),
    );

    focusService().reset();
    await tester.pump();
    await tester.pump();
    expect(find.byType(RouteSheet), findsNothing);
    await advance(
      tester,
      clock,
      const Duration(minutes: 6),
      step: const Duration(seconds: 10),
    );
    expect(client.lineStatus.requests, hasLength(1));
  });

  testWidgets('when the line status cannot be had, the sheet shows no '
      'banner and nothing else changes', (tester) async {
    client.live.lines['73'] = [_bus('A', 1000, clock: clock)];
    client.lineStatus
      ..held.add(lineDisruption('73', reason: 'Roadworks'))
      ..error = Exception('server down');
    await openRoute(tester);

    expect(client.lineStatus.requests, hasLength(1));
    expect(find.byKey(LineStatusNotice.keyFor('73')), findsNothing);
    expect(find.text('1 bus running'), findsOneWidget);
    expect(find.byKey(SpacingStrip.busKey('A')), findsOneWidget);
  });

  testWidgets('a bus is placed where the map draws it now, not at its last '
      'fix, so it passes a bus it has caught up with and the gaps follow', (
    tester,
  ) async {
    client.live.lines['73'] = [
      _bus('M', 3200, clock: clock),
      _bus('N', 3400, clock: clock),
      _bus('P', 4600, clock: clock),
    ];
    await openRoute(tester);
    // Only M is on the live stream, moving at 10 m/s.
    client.live.latest.send(
      snapshot(clock.now, [_bus('M', 3200, clock: clock, v: 10)]),
    );
    await tester.pump();
    await tester.pump();

    _expectInOrder(tester, [
      SpacingStrip.busKey('M'),
      SpacingStrip.busKey('N'),
      SpacingStrip.busKey('P'),
    ]);
    expect(find.byKey(SpacingStrip.gapKey('N', 'P')), findsOneWidget);

    // No message comes, but the drawn M runs on past N.
    await advance(tester, clock, const Duration(seconds: 25), step: second);

    _expectInOrder(tester, [
      SpacingStrip.stopKey('b'),
      SpacingStrip.busKey('N'),
      SpacingStrip.busKey('M'),
      SpacingStrip.gapKey('M', 'P'),
      SpacingStrip.busKey('P'),
      SpacingStrip.stopKey('c'),
    ]);
    expect(find.byKey(SpacingStrip.gapKey('N', 'P')), findsNothing);
  });

  testWidgets('a moving bus the map does not draw is carried on from its fix '
      'like the drawn one behind it, so they are not taken as bunched', (
    tester,
  ) async {
    client.live.lines['73'] = [
      _bus('R', 3200, clock: clock, v: 10),
      _bus('Q', 3500, clock: clock, v: 14),
    ];
    await openRoute(tester);
    // Only R is on the live stream.
    client.live.latest.send(
      snapshot(clock.now, [_bus('R', 3200, clock: clock, v: 10)]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('2 buses running'), findsOneWidget);

    // R is drawn about 300 m on; Q, at its fix, would be beside it.
    await advance(tester, clock, const Duration(seconds: 25), step: second);

    _expectInOrder(tester, [
      SpacingStrip.busKey('R'),
      SpacingStrip.busKey('Q'),
    ]);
    expect(find.byKey(SpacingStrip.bunchKey('R')), findsNothing);
    expect(find.byKey(SpacingStrip.bunchKey('Q')), findsNothing);
    expect(find.text('2 buses running'), findsOneWidget);
  });
}
