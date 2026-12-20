import 'dart:convert';

import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;
import 'package:bustracker_server/src/feeds/non_empty.dart';

import 'network_source.dart';

/// The lines in a `/Line/Mode/bus` (or `/Line/{id}`) response.
///
/// Throws [FormatException] when the body is not a list of lines.
List<NetworkLine> parseLines(Object? json) => _readingShape('line list', () {
  return [
    for (final line in _list(json, 'line list'))
      NetworkLine(
        id: _string(_map(line, 'line')['id'], 'line id'),
        name: line['name'] as String? ?? line['id'] as String,
      ),
  ];
});

/// A `/Line/{id}/Route/Sequence/{direction}` response.
///
/// `lineStrings` is a list of JSON-encoded strings, each needing its own
/// decode, with coordinates as [lon, lat]. The points come back as
/// [GeoPoint]s, so nothing past here sees the GeoJSON order.
///
/// Throws [FormatException] when the body does not have that shape, including
/// any coordinate that is not a finite, in-range [lon, lat] pair.
RouteSequence parseRouteSequence(
  Object? json, {
  required String lineId,
  required TravelDirection direction,
}) => _readingShape('route sequence', () {
  final body = _map(json, 'route sequence');
  return RouteSequence(
    lineId: lineId,
    direction: direction,
    stopSequences: [
      for (final sequence in _listOrEmpty(body['stopPointSequences']))
        _stopSequence(_map(sequence, 'stop sequence')),
    ],
    lineStrings: [
      for (final encoded in _listOrEmpty(body['lineStrings']))
        ..._lineString(jsonDecode(_string(encoded, 'lineString'))),
    ],
    orderedRoutes: [
      for (final route in _listOrEmpty(body['orderedLineRoutes']))
        _orderedRoute(_map(route, 'ordered route')),
    ],
  );
});

StopSequence _stopSequence(Map sequence) => StopSequence(
  stops: [
    for (final stop in _listOrEmpty(sequence['stopPoint']))
      _stop(_map(stop, 'stop')),
  ],
);

SequenceStop _stop(Map stop) => SequenceStop(
  naptanId: _string(stop['id'], 'stop id'),
  name: _string(stop['name'], 'stop name'),
  position: _point(lat: stop['lat'], lon: stop['lon']),
  stopLetter: nonEmpty(stop['stopLetter'] as String?),
  towards: nonEmpty(stop['towards'] as String?),
);

OrderedRoute _orderedRoute(Map route) => OrderedRoute(
  name: route['name'] as String? ?? '',
  naptanIds: [
    for (final id in _listOrEmpty(route['naptanIds'])) _string(id, 'naptanId'),
  ],
  serviceType: nonEmpty(route['serviceType'] as String?),
);

/// One decoded lineString: a list of polylines, each a list of [lon, lat].
/// A bare polyline (one level less nesting) is accepted too.
List<List<GeoPoint>> _lineString(Object? decoded) {
  final lines = _list(decoded, 'lineString');
  if (lines.isNotEmpty &&
      lines.first is List &&
      (lines.first as List).isNotEmpty &&
      (lines.first as List).first is num) {
    return [_polyline(lines)];
  }
  return [for (final line in lines) _polyline(_list(line, 'polyline'))];
}

List<GeoPoint> _polyline(List coordinates) => [
  for (final c in coordinates) _coordinate(c),
];

GeoPoint _coordinate(Object? c) {
  if (c is! List || c.length < 2) {
    throw FormatException('Coordinate is not a [lon, lat] pair: $c');
  }
  return _point(lon: c[0], lat: c[1]);
}

GeoPoint _point({required Object? lat, required Object? lon}) {
  if (lat is! num || lon is! num) {
    throw FormatException('Coordinate is not numeric: $lat, $lon');
  }
  final la = lat.toDouble();
  final lo = lon.toDouble();
  if (!la.isFinite || !lo.isFinite || la.abs() > 90 || lo.abs() > 180) {
    throw FormatException('Coordinate out of range: $la, $lo');
  }
  return GeoPoint(la, lo);
}

Map _map(Object? value, String what) =>
    value is Map ? value : throw FormatException('$what is not an object');

List _list(Object? value, String what) =>
    value is List ? value : throw FormatException('$what is not a list');

List _listOrEmpty(Object? value) =>
    value == null ? const [] : _list(value, 'field');

String _string(Object? value, String what) =>
    value is String ? value : throw FormatException('$what is not a string');

/// Turns any remaining cast or index failure on an unexpected body into a
/// [FormatException], so callers handle one kind of "the feed changed shape".
T _readingShape<T>(String what, T Function() read) {
  try {
    return read();
  } on TypeError catch (e) {
    throw FormatException('Unexpected $what shape: $e');
  } on ArgumentError catch (e) {
    // RangeError is an ArgumentError.
    throw FormatException('Unexpected $what shape: $e');
  }
}
