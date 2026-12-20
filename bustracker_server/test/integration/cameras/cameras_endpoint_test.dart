import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/features/cameras/camera_index.dart';
import 'package:bustracker_server/src/features/cameras/camera_refresh_future_call.dart';
import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/fake_camera_source.dart';
import '../support/fake_clock.dart';
import '../support/fake_network_source.dart';
import '../support/network_seed.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

/// Camera ids only this suite uses, so it never meets another suite's rows
/// on the shared test database.
String _camera(int n) => '99201.${n.toString().padLeft(5, '0')}';

void main() {
  recordLogs();

  withServerpod('Given the cameras endpoint', (sessionBuilder, endpoints) {
    late FakeNetworkSource network;
    late FakeCameraSource cameras;

    setUp(() {
      network = FakeNetworkSource();
      cameras = FakeCameraSource();
      resetSharedState();
      NetworkIndex.shared = NetworkIndex();
      CameraIndex.shared = CameraIndex();
    });

    Future<void> refreshNetwork() =>
        seedNetwork(sessionBuilder.build(), network);

    Future<void> refreshCameras() => runCameraRefresh(
      sessionBuilder.build(),
      source: cameras,
      budget: TflBudget(),
    );

    Future<RouteShape> stored(String lineId, RouteDirection direction) =>
        storedShape(sessionBuilder.build(), lineId, direction);

    /// Vertex [i] of the stored route 73 outbound shape.
    Future<GeoPoint> outboundVertex(int i) async {
      final points = (await stored('73', RouteDirection.outbound)).points;
      return GeoPoint(points[2 * i], points[2 * i + 1]);
    }

    /// A camera [north] degrees north of route 73 outbound's vertex [i],
    /// naming no facing, so it is matched by distance alone and these tests
    /// don't depend on which way route 73 runs at [i].
    Future<Map<String, Object?>> cameraBeside(
      int n,
      int i, {
      double north = 0.0001,
      bool available = true,
    }) async {
      final at = await outboundVertex(i);
      return jamCamEntry(
        _camera(n),
        lat: at.lat + north,
        lon: at.lon,
        view: 'Home',
        available: available,
      );
    }

    Future<RouteCameras?> along(String lineId, RouteDirection direction) =>
        endpoints.cameras.alongRoute(sessionBuilder, lineId, direction);

    List<String> ids(RouteCameras route) => [
      for (final c in route.cameras) c.cameraId,
    ];

    test('when cameras lie along a route then it lists the working ones '
        'beside it in order along the shape', () async {
      await refreshNetwork();
      cameras.entries.addAll([
        await cameraBeside(1, 100),
        await cameraBeside(2, 20),
        await cameraBeside(3, 60),
        await cameraBeside(4, 80, available: false),
        // About 1.1 km north of the route.
        await cameraBeside(5, 40, north: 0.01),
      ]);
      await refreshCameras();

      final route = (await along('73', RouteDirection.outbound))!;

      expect(ids(route), [_camera(2), _camera(3), _camera(1)]);
      final s = [for (final c in route.cameras) c.s];
      expect(s, orderedEquals([...s]..sort()));
      for (final c in route.cameras) {
        // 0.0001 degrees of latitude is 11 m; the line may run nearer.
        expect(c.offsetMetres, lessThanOrEqualTo(11.2));
      }
      final shape = await stored('73', RouteDirection.outbound);
      expect(route.routeVersion, shape.version);
      expect(
        route.cameraVersion,
        (await endpoints.cameras.all(sessionBuilder))!.version,
      );
      expect(
        (await along(' N73 ', RouteDirection.outbound)),
        isNull,
        reason: 'no N73 shape is stored',
      );
    });

    test('when no shape is stored for the line then the answer is null, '
        'and a shape with no cameras near gives an empty list', () async {
      await refreshNetwork();
      cameras.entries.add(jamCamEntry(_camera(1), lat: 51.40, lon: -0.30));
      await refreshCameras();

      expect(await along('999', RouteDirection.outbound), isNull);
      final route = (await along('73', RouteDirection.inbound))!;
      expect(route.cameras, isEmpty);
    });

    test('when a route passes a camera twice then the camera is listed at '
        'each pass', () async {
      // Out east along one road for about 1 km, back west along another
      // 20 m north of it, with the camera between the two.
      await RouteShape.db.insertRow(
        sessionBuilder.build(),
        RouteShape(
          lineId: 'loop99201',
          direction: RouteDirection.outbound,
          points: const [
            51.5,
            -0.1,
            51.5,
            -0.0856,
            51.50018,
            -0.0856,
            51.50018,
            -0.1,
          ],
          stopNaptanIds: const [],
          version: 'loop-v1',
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      await RouteShape.db.insertRow(
        sessionBuilder.build(),
        RouteShape(
          lineId: 'loop99201',
          direction: RouteDirection.inbound,
          points: const [51.50018, -0.0856, 51.50018, -0.1],
          stopNaptanIds: const [],
          version: 'loop-v2',
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      cameras.entries.add(jamCamEntry(_camera(1), lat: 51.50009, lon: -0.0928));
      await refreshCameras();

      final loop = (await along('loop99201', RouteDirection.outbound))!;

      expect(ids(loop), [_camera(1), _camera(1)]);
      expect(loop.cameras[0].s, closeTo(500, 5));
      expect(loop.cameras[1].s, closeTo(1520, 5));
      for (final c in loop.cameras) {
        expect(c.offsetMetres, closeTo(10, 1));
      }
      final back = (await along('loop99201', RouteDirection.inbound))!;
      expect(back.routeVersion, 'loop-v2');
      expect(ids(back), [_camera(1)]);
      expect(back.cameras.single.s, closeTo(500, 5));
    });

    test('when a camera is about 60 m from every road the route takes then '
        'it is not on the route', () async {
      await RouteShape.db.insertRow(
        sessionBuilder.build(),
        RouteShape(
          lineId: 'straight99201',
          direction: RouteDirection.outbound,
          points: const [51.5, -0.1, 51.5, -0.0856],
          stopNaptanIds: const [],
          version: 'straight-v1',
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      cameras.entries.addAll([
        // 0.00054 degrees of latitude is 60 m; 0.00027 is 30 m.
        jamCamEntry(_camera(1), lat: 51.50054, lon: -0.0928),
        jamCamEntry(_camera(2), lat: 51.49973, lon: -0.0928),
      ]);
      await refreshCameras();

      final route = (await along('straight99201', RouteDirection.outbound))!;

      expect(ids(route), [_camera(2)]);
    });

    /// Stores an outbound shape for [lineId] through [points], flattened as
    /// `[lat, lon, ...]`.
    Future<void> storeShape(String lineId, List<double> points) async {
      await RouteShape.db.insertRow(
        sessionBuilder.build(),
        RouteShape(
          lineId: lineId,
          direction: RouteDirection.outbound,
          points: points,
          stopNaptanIds: const [],
          version: '$lineId-v1',
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }

    test('when a camera beside the route looks along it then it is on the '
        'route, and one looking down the cross street is not', () async {
      // About 1 km east along latitude 51.5.
      await storeShape('straight99201', const [51.5, -0.1, 51.5, -0.0856]);
      cameras.entries.addAll([
        // 0.00009 degrees of latitude is 10 m.
        jamCamEntry(
          _camera(1),
          lat: 51.50009,
          lon: -0.0950,
          view: 'WEST-A10 twds Shoreditch',
        ),
        jamCamEntry(
          _camera(2),
          lat: 51.49991,
          lon: -0.0928,
          view: 'N\\/B Side St',
        ),
        // Looking south east, 45 degrees off the road: near enough.
        jamCamEntry(
          _camera(3),
          lat: 51.50009,
          lon: -0.0900,
          view: 'S/E Facing (Home)',
        ),
      ]);
      await refreshCameras();

      final route = (await along('straight99201', RouteDirection.outbound))!;

      expect(ids(route), [_camera(1), _camera(3)]);
    });

    test('when the route turns at a camera then a camera looking along the '
        'road it turns into is on the route', () async {
      // East along latitude 51.5 for about 1 km, then north for 1 km.
      await storeShape('turn99201', const [
        51.5,
        -0.1,
        51.5,
        -0.0856,
        51.509,
        -0.0856,
      ]);
      cameras.entries.addAll([
        // 10 m south of the eastward road, 10 m short of the corner
        // (0.000144 degrees of longitude is 10 m here): its pass is on the
        // eastward segment, and only the road leaving the corner runs
        // north.
        jamCamEntry(
          _camera(1),
          lat: 51.49991,
          lon: -0.085744,
          view: 'North Facing',
        ),
        // The same way, 200 m before the corner: every way there is east.
        jamCamEntry(
          _camera(2),
          lat: 51.49991,
          lon: -0.0885,
          view: 'North Facing',
        ),
      ]);
      await refreshCameras();

      final route = (await along('turn99201', RouteDirection.outbound))!;

      expect(ids(route), [_camera(1)]);
      expect(route.cameras.single.s, closeTo(988, 5));
    });

    test('when a camera names no facing then it is on the route only close '
        'beside it', () async {
      await storeShape('straight99201', const [51.5, -0.1, 51.5, -0.0856]);
      cameras.entries.addAll([
        // 0.000135 degrees of latitude is 15 m; 0.000315 is 35 m.
        jamCamEntry(_camera(1), lat: 51.500135, lon: -0.0950, view: 'Home'),
        jamCamEntry(
          _camera(2),
          lat: 51.500315,
          lon: -0.0928,
          view: 'Zoom - Grange Road',
        ),
      ]);
      await refreshCameras();

      final route = (await along('straight99201', RouteDirection.outbound))!;

      expect(ids(route), [_camera(1)]);
      expect(route.cameras.single.offsetMetres, closeTo(15, 1));
    });

    test('when the app already holds the current list then the answer is '
        'null, and a stale copy gets the list', () async {
      cameras.entries.addAll([
        jamCamEntry(_camera(1), lat: 51.53, lon: -0.10),
        jamCamEntry(_camera(2), lat: 51.52, lon: -0.11, available: false),
      ]);
      await refreshCameras();

      final list = (await endpoints.cameras.all(sessionBuilder))!;
      expect([for (final c in list.cameras) c.cameraId], [_camera(1)]);

      expect(
        await endpoints.cameras.all(sessionBuilder, knownVersion: list.version),
        isNull,
      );
      final stale = await endpoints.cameras.all(
        sessionBuilder,
        knownVersion: 'not-the-version',
      );
      expect(stale?.version, list.version);
    });

    test('when a route shape changes then its cameras are matched again '
        'without a camera refresh', () async {
      await refreshNetwork();
      cameras.entries.addAll([
        await cameraBeside(1, 20),
        await cameraBeside(2, 60),
        await cameraBeside(3, 100),
      ]);
      await refreshCameras();
      final before = (await along('73', RouteDirection.outbound))!;
      expect(ids(before), [_camera(1), _camera(2), _camera(3)]);

      // TfL now draws the outbound line the other way round.
      final original = route73(TravelDirection.outbound);
      network.setSequence(
        RouteSequence(
          lineId: '73',
          direction: TravelDirection.outbound,
          stopSequences: const [],
          lineStrings: [original.lineStrings.first.reversed.toList()],
        ),
      );
      await refreshNetwork();

      final after = (await along('73', RouteDirection.outbound))!;
      expect(after.routeVersion, isNot(before.routeVersion));
      expect(after.cameraVersion, before.cameraVersion);
      expect(ids(after), [_camera(3), _camera(2), _camera(1)]);
    });

    test('when a client spends its network allowance then camera calls are '
        'refused, counted with the network calls', () async {
      final clock = FakeClock(DateTime.utc(2026, 12, 13, 9));
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => const ClientAddress(clientIp: '203.0.113.5'),
      );
      await refreshNetwork();
      cameras.entries.add(await cameraBeside(1, 20));
      await refreshCameras();

      for (var i = 0; i < Limits.networkData.burst; i++) {
        if (i.isEven) {
          await endpoints.cameras.all(sessionBuilder);
        } else {
          await along('73', RouteDirection.outbound);
        }
      }

      final refused = throwsA(isA<RateLimitedException>());
      await expectLater(endpoints.cameras.all(sessionBuilder), refused);
      await expectLater(along('73', RouteDirection.outbound), refused);
      await expectLater(endpoints.network.lines(sessionBuilder), refused);

      clock.advance(Limits.networkData.refillTime);
      await expectLater(endpoints.cameras.all(sessionBuilder), completes);
    });
  });
}
