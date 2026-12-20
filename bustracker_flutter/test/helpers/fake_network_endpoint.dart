import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:latlong2/latlong.dart';

import 'builders.dart' as build;

/// The largest box of stops the server lists, in degrees: a copy of
/// `NetworkEndpoint.maxLatSpan` and `maxLonSpan` in
/// bustracker_server/lib/src/features/network/network_endpoint.dart.
const serverMaxStopLatSpan = 0.1;
const serverMaxStopLonSpan = 0.15;

/// The most stops one `stopsInBounds` answer lists:
/// `NetworkEndpoint.maxStopsInBounds`.
const serverMaxStopsInBounds = 1000;

/// The network endpoint, and the fake server's catalogue of stops and lines
/// that search and favourites also answer from.
///
/// Fill the catalogue with [addStop] and [addLine], and the routes with
/// [addRoute]. `stop` answers [stopDetails] for the id, or the catalogued
/// stop with the lines it was added with, outbound; `routeStops` answers
/// [routeStopLists]; `stopSummaries` and
/// `stopsInBounds` list catalogued stops in the box nearest its centre
/// first, refusing a box larger than the server's, as the server does.
/// Every request is recorded, and [error] fails all of these while set
/// (route shapes have their own [shapeError] and [shapeHolds], and route
/// stops [routeStopsError] as well).
class FakeNetworkEndpoint extends EndpointNetwork {
  FakeNetworkEndpoint(super.caller);

  /// When the catalogue's rows were last updated.
  static final updatedAt = DateTime.utc(2026, 12, 1);

  /// The shapes the server holds, by (line, direction).
  final shapes = <(String, RouteDirection), RouteShape>{};

  /// Thrown by every routeShape request while set, as an outage would.
  Object? shapeError;

  /// Answers to routeShape for a (line, direction) wait for these, as a
  /// slow line's would.
  final shapeHolds = <(String, RouteDirection), Future<void>>{};

  /// Thrown by every routeStops request while set, after [error].
  Object? routeStopsError;

  /// Every routeShape answer waits for this too while set.
  Future<void>? allShapesHold;

  /// How many routeShape requests are under way, and the most there were
  /// at once.
  int shapesInFlight = 0;
  int maxShapesInFlight = 0;

  /// Every routeShape request, in order.
  final shapeRequests =
      <({String lineId, RouteDirection direction, String? knownVersion})>[];

  /// The stops the server knows, by NaPTAN id, with the lines calling at
  /// each.
  final stops = <String, StopSummary>{};

  /// The lines the server knows, in route-number order.
  final busLines = <BusLine>[];

  /// What `stop` answers for an id, overriding the catalogue's bare stop.
  final stopDetails = <String, StopDetail>{};

  /// What `routeStops` answers, by (line id, direction).
  final routeStopLists = <(String, RouteDirection), RouteStops>{};

  /// Thrown by stop, routeStops, stopSummaries, stopsInBounds and lines
  /// while set.
  Object? error;

  /// Every stopSummaries request, in order.
  final stopSummaryRequests =
      <
        ({
          double minLat,
          double minLon,
          double maxLat,
          double maxLon,
          int? limit,
        })
      >[];

  /// Every stopsInBounds request, in order.
  final stopsInBoundsRequests =
      <({double minLat, double minLon, double maxLat, double maxLon})>[];

  /// Every stop request's id, in order.
  final stopRequests = <String>[];

  /// Every routeStops request, in order.
  final routeStopsRequests = <(String, RouteDirection)>[];

  /// How many times the line list was asked for.
  int lineRequests = 0;

  /// Catalogues a stop and returns it as stop lists carry it.
  StopSummary addStop(
    String naptanId,
    String name, {
    required double lat,
    required double lon,
    String? letter,
    String? towards,
    List<String> lines = const [],
  }) {
    final summary = StopSummary(
      stop: BusStop(
        naptanId: naptanId,
        name: name,
        stopLetter: letter,
        towards: towards,
        lat: lat,
        lon: lon,
        updatedAt: updatedAt,
      ),
      lineNames: lines,
    );
    stops[naptanId] = summary;
    return summary;
  }

  /// Catalogues a line, [name] defaulting to [lineId] in capitals. The id is
  /// kept in lower case, as the server keeps it.
  BusLine addLine(String lineId, {String? name}) {
    final line = BusLine(
      lineId: lineId.toLowerCase(),
      name: name ?? lineId.toUpperCase(),
      updatedAt: updatedAt,
    );
    busLines.add(line);
    return line;
  }

  /// Puts line [lineId]'s route in [direction] on the server: its shape
  /// through [points] and, unless [stops] is empty, its stops by id in
  /// order, each called `Stop <id>` at its straight-line distance from the
  /// first, the last its terminus.
  void addRoute(
    String lineId,
    List<LatLng> points, {
    RouteDirection direction = RouteDirection.outbound,
    Map<String, LatLng> stops = const {},
  }) {
    shapes[(lineId, direction)] = build.routeShape(
      lineId,
      points,
      direction: direction,
    );
    if (stops.isEmpty) return;
    final first = stops.values.first;
    routeStopLists[(lineId, direction)] = RouteStops(
      lineId: lineId,
      direction: direction,
      version: 'v1',
      stops: [
        for (final MapEntry(:key, :value) in stops.entries)
          build.busStop(key, value),
      ],
      stopS: [
        for (final at in stops.values)
          const Distance().as(LengthUnit.Meter, first, at),
      ],
      terminusName: 'Stop ${stops.keys.last}',
    );
  }

  /// The catalogued line [lineId], ignoring case, or null.
  BusLine? lineById(String lineId) {
    final id = lineId.trim().toLowerCase();
    for (final line in busLines) {
      if (line.lineId == id) return line;
    }
    return null;
  }

  @override
  Future<RouteShape?> routeShape(
    String lineId,
    RouteDirection direction, {
    String? knownVersion,
  }) async {
    shapeRequests.add((
      lineId: lineId,
      direction: direction,
      knownVersion: knownVersion,
    ));
    shapesInFlight++;
    if (shapesInFlight > maxShapesInFlight) maxShapesInFlight = shapesInFlight;
    try {
      final hold = shapeHolds[(lineId, direction)];
      if (hold != null) await hold;
      final all = allShapesHold;
      if (all != null) await all;
    } finally {
      shapesInFlight--;
    }
    final error = shapeError;
    if (error != null) throw error;
    final shape = shapes[(lineId, direction)];
    if (shape == null || shape.version == knownVersion) return null;
    return shape;
  }

  @override
  Future<StopDetail?> stop(String naptanId) async {
    _check();
    stopRequests.add(naptanId);
    final detail = stopDetails[naptanId];
    if (detail != null) return detail;
    final summary = stops[naptanId];
    if (summary == null) return null;
    return StopDetail(
      stop: summary.stop,
      lines: [
        for (final name in summary.lineNames)
          StopLine(
            lineId: name.toLowerCase(),
            name: name,
            direction: RouteDirection.outbound,
            terminusName:
                routeStopLists[(name.toLowerCase(), RouteDirection.outbound)]
                    ?.terminusName ??
                'Somewhere',
          ),
      ],
    );
  }

  @override
  Future<RouteStops?> routeStops(
    String lineId,
    RouteDirection direction,
  ) async {
    _check();
    routeStopsRequests.add((lineId, direction));
    final stopsError = routeStopsError;
    if (stopsError != null) throw stopsError;
    return routeStopLists[(lineId.toLowerCase(), direction)];
  }

  @override
  Future<List<BusLine>> lines() async {
    _check();
    lineRequests++;
    return List.of(busLines);
  }

  @override
  Future<List<StopSummary>> stopSummaries(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int? limit,
  }) async {
    _check();
    stopSummaryRequests.add((
      minLat: minLat,
      minLon: minLon,
      maxLat: maxLat,
      maxLon: maxLon,
      limit: limit,
    ));
    _checkBounds(minLat, minLon, maxLat, maxLon);
    final wanted = math.min(limit ?? 20, 100);
    if (wanted <= 0) return [];
    return _inBox(minLat, minLon, maxLat, maxLon).take(wanted).toList();
  }

  @override
  Future<StopsInBounds> stopsInBounds(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) async {
    _check();
    stopsInBoundsRequests.add((
      minLat: minLat,
      minLon: minLon,
      maxLat: maxLat,
      maxLon: maxLon,
    ));
    _checkBounds(minLat, minLon, maxLat, maxLon);
    final inBox = _inBox(minLat, minLon, maxLat, maxLon);
    return StopsInBounds(
      stops: [
        for (final summary in inBox.take(serverMaxStopsInBounds)) summary.stop,
      ],
      truncated: inBox.length > serverMaxStopsInBounds,
    );
  }

  /// What the server refuses: an inverted box, or one larger than
  /// [serverMaxStopLatSpan] by [serverMaxStopLonSpan].
  static void _checkBounds(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) {
    if (maxLat - minLat > serverMaxStopLatSpan ||
        maxLon - minLon > serverMaxStopLonSpan ||
        minLat > maxLat ||
        minLon > maxLon) {
      throw InvalidBoundsException(message: 'Bounds are invalid.');
    }
  }

  /// The catalogued stops in the box, nearest its centre first.
  List<StopSummary> _inBox(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) {
    final centreLat = (minLat + maxLat) / 2;
    final centreLon = (minLon + maxLon) / 2;
    final lonScale = math.cos(centreLat * math.pi / 180);
    double away(BusStop s) =>
        math.pow(s.lat - centreLat, 2) +
        math.pow((s.lon - centreLon) * lonScale, 2).toDouble();
    return [
      for (final summary in stops.values)
        if (summary.stop.lat >= minLat &&
            summary.stop.lat <= maxLat &&
            summary.stop.lon >= minLon &&
            summary.stop.lon <= maxLon)
          summary,
    ]..sort((a, b) => away(a.stop).compareTo(away(b.stop)));
  }

  void _check() {
    final failure = error;
    if (failure != null) throw failure;
  }
}
