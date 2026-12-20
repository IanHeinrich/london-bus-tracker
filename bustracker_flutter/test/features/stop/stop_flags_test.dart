import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import '../../helpers/angel_station.dart';
import '../../helpers/builders.dart';
import '../../helpers/fake_client.dart';
import '../../helpers/fake_clock.dart';
import '../../helpers/frames.dart';
import '../../helpers/map_probes.dart';
import '../../helpers/open_sheet.dart';
import '../../helpers/pump_app.dart';

/// A traffic camera just ahead of where the stuck bus stands on the 73.
const _upper = '00001.08800';
const _upperAt = LatLng(51.5330, -0.1050);

Finder _row(String plate) => find.byKey(ValueKey('arrival:$plate:trip-$plate'));

Finder _inRow(String plate, Finder finder) =>
    find.descendant(of: _row(plate), matching: finder);

Finder _note(String plate) =>
    find.byKey(ValueKey('arrival-note:$plate:trip-$plate'));

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  late FakeClient client;
  late FakeClock clock;

  setUp(() {
    client = FakeClient();
    clock = FakeClock();
    addAngelStation(client.network);
    client.cameras.addCamera(
      _upper,
      'Upper St / Islington Green',
      lat: _upperAt.latitude,
      lon: _upperAt.longitude,
    );
  });

  /// Starts the app and opens Angel Station, its sheet dragged up to show
  /// every row.
  Future<void> openStop(
    WidgetTester tester, {
    Map<String, Object>? preferences,
  }) async {
    await pumpApp(
      tester,
      client: client,
      clock: clock,
      preferences: preferences,
    );
    await openSheet(tester, const StopFocus(angel));
  }

  /// A 73 due in [due], its bus [plate] stuck 1 km along the route for the
  /// last 4 min.
  StopArrival stuckArrival(String plate, {Duration due = Duration.zero}) {
    final now = clock.now;
    return arrival(
      plate,
      now,
      due: due + const Duration(minutes: 3),
      vehicle: liveBus(
        plate,
        at: angelAt,
        recordedAt: now.subtract(const Duration(seconds: 10)),
        s: 1000,
        stuckSince: now.subtract(const Duration(minutes: 4, seconds: 10)),
      ),
      stopsAway: 3,
      metresAway: 800,
    );
  }

  /// One 73 for each of [minutes], due that many minutes from now, plate
  /// `LTZ<minutes>`.
  List<StopArrival> due73(List<int> minutes) => [
    for (final minute in minutes)
      arrival('LTZ$minute', clock.now, due: Duration(minutes: minute)),
  ];

  group('a stuck bus', () {
    testWidgets('says under its freshness how long it has not moved, '
        'ticking, with a link to the camera in its window; the link opens '
        'that camera on the bus, and back returns to the stop', (
      tester,
    ) async {
      client.cameras.routes[('73', RouteDirection.outbound)] = [
        RouteCamera(cameraId: _upper, s: 1300, offsetMetres: 5),
      ];
      client.arrivals.stops[angel] = [stuckArrival('LTZ1001')];
      await openStop(tester);

      const words = 'Not moving for 4 min · see camera';
      expect(_inRow('LTZ1001', find.text(words)), findsOneWidget);
      expect(
        _top(tester, _inRow('LTZ1001', find.text(words))),
        greaterThan(_top(tester, _inRow('LTZ1001', find.text('GPS 10 s ago')))),
      );

      await advance(tester, clock, const Duration(minutes: 1), step: second);
      expect(
        _inRow('LTZ1001', find.text('Not moving for 5 min · see camera')),
        findsOneWidget,
      );

      await tester.tap(_inRow('LTZ1001', find.textContaining('see camera')));
      await tester.pump();
      expect(
        currentFocus(),
        const CameraFocus(
          _upper,
          from: BusFocus('LTZ1001', fromStop: angel),
        ),
      );

      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await settle(tester);
      expect(currentFocus(), const StopFocus(angel));
      expect(find.byType(StopSheet), findsOneWidget);
    });

    for (final (name, routeCameras, preferences) in [
      (
        'with no camera in its window',
        // 1 km ahead of the bus: past the stuck window's 400 m.
        [RouteCamera(cameraId: _upper, s: 2000, offsetMetres: 5)],
        null,
      ),
      (
        'with the cameras turned off',
        [RouteCamera(cameraId: _upper, s: 1300, offsetMetres: 5)],
        {TrafficCameraService.shownKey: false},
      ),
    ]) {
      testWidgets('$name says only that it is not moving', (tester) async {
        client.cameras.routes[('73', RouteDirection.outbound)] = routeCameras;
        client.arrivals.stops[angel] = [stuckArrival('LTZ1001')];
        await openStop(tester, preferences: preferences);

        expect(
          _inRow('LTZ1001', find.text('Not moving for 4 min')),
          findsOneWidget,
        );
        expect(find.textContaining('see camera'), findsNothing);
      });
    }

    testWidgets('turning the cameras on while the stop is open links the '
        'camera at once, without waiting for the next arrivals', (
      tester,
    ) async {
      client.cameras.routes[('73', RouteDirection.outbound)] = [
        RouteCamera(cameraId: _upper, s: 1300, offsetMetres: 5),
      ];
      client.arrivals.stops[angel] = [stuckArrival('LTZ1001')];
      await openStop(
        tester,
        preferences: {TrafficCameraService.shownKey: false},
      );
      expect(find.textContaining('see camera'), findsNothing);
      final asked = client.arrivals.stopRequests.length;

      await locator<TrafficCameraService>().setShown(true);
      await tester.pumpAndSettle();
      expect(
        _inRow('LTZ1001', find.text('Not moving for 4 min · see camera')),
        findsOneWidget,
      );
      expect(client.arrivals.stopRequests, hasLength(asked));
    });

    testWidgets('is no longer said to be still once its fix is stale, as '
        'while the polls fail', (tester) async {
      client.arrivals.stops[angel] = [stuckArrival('LTZ1001')];
      await openStop(tester);
      client.arrivals.error = Exception('server down');

      await advance(tester, clock, const Duration(seconds: 60), step: second);
      expect(
        _inRow('LTZ1001', find.text('Not moving for 5 min')),
        findsOneWidget,
      );

      await advance(tester, clock, const Duration(seconds: 30), step: second);
      expect(_row('LTZ1001'), findsOneWidget);
      expect(find.textContaining('Not moving'), findsNothing);
    });

    testWidgets('a moving bus says nothing of it', (tester) async {
      final now = clock.now;
      client.arrivals.stops[angel] = [
        arrival(
          'LTZ1001',
          now,
          due: const Duration(minutes: 3),
          vehicle: liveBus(
            'LTZ1001',
            at: angelAt,
            recordedAt: now.subtract(const Duration(seconds: 10)),
            s: 1000,
          ),
        ),
      ];
      await openStop(tester);

      expect(_inRow('LTZ1001', find.text('GPS 10 s ago')), findsOneWidget);
      expect(find.textContaining('Not moving'), findsNothing);
    });
  });

  group('the spacing of a line\'s buses', () {
    for (final (name, minutes, notedOn, words) in [
      (
        'two together then a long wait',
        [2, 3, 19],
        'LTZ3',
        'Two together, then 16 min gap',
      ),
      (
        'two together then nothing predicted',
        [2, 3],
        'LTZ3',
        'Two together, then nothing for 25+ min',
      ),
      (
        'three together then a long wait',
        [2, 3, 4, 20],
        'LTZ4',
        'Three together, then 16 min gap',
      ),
      (
        'a lone bus then a long wait',
        [2, 18],
        'LTZ2',
        '16 min gap after this one',
      ),
    ]) {
      testWidgets('$name is noted on the row the wait starts after', (
        tester,
      ) async {
        client.arrivals.stops[angel] = due73(minutes);
        await openStop(tester);

        expect(find.byType(ArrivalRow), findsNWidgets(minutes.length));
        expect(_inRow(notedOn, find.text(words)), findsOneWidget);
        expect(find.text(words), findsOneWidget);
        for (final minute in minutes) {
          if ('LTZ$minute' != notedOn) {
            expect(_note('LTZ$minute'), findsNothing);
          }
        }
      });
    }

    testWidgets('evenly spaced buses have no notes', (tester) async {
      client.arrivals.stops[angel] = due73([2, 8, 14, 20, 26]);
      await openStop(tester);

      expect(find.byType(ArrivalRow), findsNWidgets(5));
      expect(find.textContaining('together'), findsNothing);
      expect(find.textContaining('gap'), findsNothing);
    });

    testWidgets('two lines are never spaced together', (tester) async {
      final now = clock.now;
      client.arrivals.stops[angel] = [
        arrival('LTZ1001', now, due: const Duration(minutes: 2)),
        arrival('LTZ2002', now, lineId: '38', due: const Duration(minutes: 3)),
        arrival('LTZ1003', now, due: const Duration(minutes: 20)),
        arrival('LTZ2004', now, lineId: '38', due: const Duration(minutes: 21)),
      ];
      await openStop(tester);

      expect(find.textContaining('together'), findsNothing);
      expect(
        _inRow('LTZ1001', find.text('18 min gap after this one')),
        findsOneWidget,
      );
      expect(
        _inRow('LTZ2002', find.text('18 min gap after this one')),
        findsOneWidget,
      );
      expect(_note('LTZ1003'), findsNothing);
      expect(_note('LTZ2004'), findsNothing);
    });

    testWidgets('a line filter keeps the line\'s notes and hides the '
        'others\'', (tester) async {
      final now = clock.now;
      client.arrivals.stops[angel] = [
        arrival('LTZ2', now, due: const Duration(minutes: 2)),
        arrival('LTZ3', now, due: const Duration(minutes: 3)),
        arrival('LTZ2002', now, lineId: '38', due: const Duration(minutes: 4)),
        arrival('LTZ2003', now, lineId: '38', due: const Duration(minutes: 22)),
        arrival('LTZ19', now, due: const Duration(minutes: 19)),
      ];
      await openStop(tester);
      const together = 'Two together, then 16 min gap';
      const lone = '18 min gap after this one';
      expect(_inRow('LTZ3', find.text(together)), findsOneWidget);
      expect(_inRow('LTZ2002', find.text(lone)), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('line-filter:73')));
      await tester.pump();
      expect(_row('LTZ2002'), findsNothing);
      expect(_inRow('LTZ3', find.text(together)), findsOneWidget);
      expect(find.text(lone), findsNothing);

      await tester.tap(find.byKey(const ValueKey('line-filter:38')));
      await tester.pump();
      expect(_row('LTZ3'), findsNothing);
      expect(find.text(together), findsNothing);
      expect(_inRow('LTZ2002', find.text(lone)), findsOneWidget);
    });
  });
}
