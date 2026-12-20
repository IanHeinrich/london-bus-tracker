import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, distanceMetres;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'builders.dart';
import 'map_probes.dart';

/// Route 73 outbound in the live map's tests: due north from Charing Cross
/// for about 2 km, inside the map's first view.
const _start = GeoPoint(51.5074, -0.1278);
const _end = GeoPoint(51.5254, -0.1278);

/// The test route's points, as the server sends them.
final liveRoute = [
  for (final point in [_start, _end]) LatLng(point.lat, point.lon),
];

/// The point [s] metres along the test route.
LatLng alongRoute(double s) {
  final f = s / distanceMetres(_start, _end);
  return LatLng(
    _start.lat + f * (_end.lat - _start.lat),
    _start.lon + f * (_end.lon - _start.lon),
  );
}

/// A bus at a fix of its own, with no position along a route.
LiveVehicle offRoute(String plate, LatLng at, DateTime recordedAt) => liveBus(
  plate,
  at: at,
  recordedAt: recordedAt,
  lineId: 'n73',
  direction: null,
  flags: const [LiveVehicleFlag.offRoute],
);

/// A bus [s] metres along the test route at [v] m/s. Its fix is [fix], or
/// the route point, so a test can tell which the app drew.
LiveVehicle onRoute(
  String plate,
  double s,
  DateTime recordedAt, {
  double v = 0,
  String lineId = '73',
  RouteDirection direction = RouteDirection.outbound,
  LatLng? fix,
}) => liveBus(
  plate,
  at: fix ?? alongRoute(s),
  recordedAt: recordedAt,
  lineId: lineId,
  direction: direction,
  s: s,
  v: v,
);

/// Expects the bus [plate] drawn at [position], to within two pixels (about
/// 3 m at the map's first zoom).
void expectDrawnAt(WidgetTester tester, String plate, LatLng position) {
  final drawn = busLayer(tester).debugPositionOf(plate);
  expect(drawn, isNotNull, reason: '$plate is not drawn');
  final expected = screenOf(tester, position);
  expect(
    (drawn! - expected).distance,
    lessThan(2),
    reason: '$plate drawn at $drawn, expected $expected',
  );
}
