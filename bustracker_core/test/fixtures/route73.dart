import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/src/geo/geo_point.dart';
import 'package:bustracker_core/src/geo/route_line.dart';
import 'package:bustracker_core/src/matching/route_direction.dart';

/// Route 73's polyline for [direction], from a TfL Route/Sequence response
/// trimmed to its line strings.
List<GeoPoint> route73Points(RouteDirection direction) {
  final file = File('test/fixtures/line73_seq_${direction.name}_full.json');
  final sequence = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final lineStrings = sequence['lineStrings'] as List<dynamic>;
  // Each line string is itself JSON: a list of lines of [lon, lat] pairs.
  final lines = jsonDecode(lineStrings.first as String) as List<dynamic>;
  return [
    for (final pair in lines.first as List<dynamic>)
      GeoPoint(
        ((pair as List<dynamic>)[1] as num).toDouble(),
        (pair[0] as num).toDouble(),
      ),
  ];
}

/// Route 73's two direction lines.
Map<RouteDirection, RouteLine> route73Lines() => {
  for (final d in RouteDirection.values) d: RouteLine(route73Points(d)),
};

/// One real BODS fix of a route 73 bus.
class Route73Fix {
  Route73Fix(this.vehicle, this.directionRef, this.position, this.recordedAt);

  final String vehicle;

  /// BODS `DirectionRef`: "1" is outbound on route 73.
  final String directionRef;

  final GeoPoint position;

  final DateTime recordedAt;

  RouteDirection get direction =>
      directionRef == '1' ? RouteDirection.outbound : RouteDirection.inbound;
}

/// The route 73 fixes in `siri_route73_match.json`, one per bus.
List<Route73Fix> route73Fixes() {
  final file = File('test/fixtures/siri_route73_match.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final row in json['route73_tfl_matched'] as List<dynamic>)
      Route73Fix(
        (row as Map<String, dynamic>)['veh'] as String,
        row['dir'] as String,
        GeoPoint(
          (row['lat'] as num).toDouble(),
          (row['lon'] as num).toDouble(),
        ),
        DateTime.parse(row['rec'] as String),
      ),
  ];
}

/// Ten minutes of route 73 fixes from `route73_capture_fixes.json`, each
/// bus's in time order.
Map<String, List<Route73Fix>> route73CaptureByVehicle() {
  final file = File('test/fixtures/route73_capture_fixes.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final byVehicle = <String, List<Route73Fix>>{};
  for (final row in json['fixes'] as List<dynamic>) {
    final [vehicle, recordedAt, directionRef, lat, lon] = row as List<dynamic>;
    byVehicle
        .putIfAbsent(vehicle as String, () => [])
        .add(
          Route73Fix(
            vehicle,
            directionRef as String,
            GeoPoint((lat as num).toDouble(), (lon as num).toDouble()),
            DateTime.parse(recordedAt as String),
          ),
        );
  }
  for (final fixes in byVehicle.values) {
    fixes.sort((a, b) => a.recordedAt.compareTo(b.recordedAt));
  }
  return byVehicle;
}
