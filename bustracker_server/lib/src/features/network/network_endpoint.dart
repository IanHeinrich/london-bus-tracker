import 'dart:math' as math;

import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'bounds.dart';
import 'ids.dart';
import 'network_index.dart';

/// The static bus network: lines, route shapes and stops.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. Lines, route shapes, route stops and one stop
/// count against [Limits.networkData]; the viewport queries against
/// [Limits.calls]. It serves only public network data and never anything
/// about who is asking.
class NetworkEndpoint extends Endpoint {
  /// The most stops one viewport query returns.
  ///
  /// A phone at the zooms where stops are drawn (about 14 and closer) sees
  /// roughly 2 km by 4 km, a few hundred stops even in central London, so
  /// this rarely truncates there.
  static const int maxStopsInBounds = 1000;

  /// The largest viewport accepted, in degrees: about 11 km by 10 km in
  /// London. Wider than that is a zoom where the app should not ask for
  /// individual stops at all.
  static const double maxLatSpan = 0.1;
  static const double maxLonSpan = 0.15;

  /// The most stops one [stopSummaries] call returns, whatever its `limit`.
  static const int maxStopSummaries = 100;

  /// How many stops [stopSummaries] returns when no `limit` is given.
  static const int defaultStopSummaries = 20;

  /// Every bus line, in route-number order: 1, 2, ... 10, ... then lettered
  /// routes by prefix (C1, ... N73, ... SL1).
  Future<List<BusLine>> lines(Session session) async {
    ClientLimits.shared.admitNetworkData(session);
    final network = await NetworkIndex.shared.current(session);
    return network.lines;
  }

  /// The shape of [lineId] (e.g. `73` or `N73`) in [direction].
  ///
  /// Null when [knownVersion] matches the stored version, so the app keeps
  /// its cached copy. Also null when no shape is stored for that line and
  /// direction.
  Future<RouteShape?> routeShape(
    Session session,
    String lineId,
    RouteDirection direction, {
    String? knownVersion,
  }) async {
    ClientLimits.shared.admitNetworkData(session);
    final network = await NetworkIndex.shared.current(session);
    final shape = network.route(normaliseLineId(lineId), direction)?.shape;
    if (shape == null || shape.version == knownVersion) return null;
    return shape;
  }

  /// Stops inside the box, nearest its centre first, at most
  /// [maxStopsInBounds] of them; `truncated` says whether any were left out.
  ///
  /// Throws [InvalidBoundsException] for an inverted or out-of-range box, or
  /// one larger than [maxLatSpan] by [maxLonSpan].
  Future<StopsInBounds> stopsInBounds(
    Session session,
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) async {
    ClientLimits.shared.admit(session);
    _checkBounds(minLat, minLon, maxLat, maxLon);
    final network = await NetworkIndex.shared.current(session);
    final stops = _nearestInBox(network, minLat, minLon, maxLat, maxLon);
    return StopsInBounds(
      stops: stops.take(maxStopsInBounds).toList(),
      truncated: stops.length > maxStopsInBounds,
    );
  }

  /// The stop with [naptanId] and every line calling at it, in route-number
  /// order with outbound first, each with the name of the stop its stored
  /// route ends at. Null for an unknown stop.
  Future<StopDetail?> stop(Session session, String naptanId) async {
    ClientLimits.shared.admitNetworkData(session);
    final network = await NetworkIndex.shared.current(session);
    final stop = network.stopIgnoringCase(naptanId.trim());
    if (stop == null) return null;
    final lines = [
      for (final route in network.routesAt(stop.naptanId))
        StopLine(
          lineId: route.lineId,
          name: network.lineName(route.lineId) ?? route.lineId,
          direction: route.direction,
          terminusName: route.terminusName ?? '',
        ),
    ];
    lines.sort((a, b) {
      final byName = compareRouteNames(a.name, b.name);
      if (byName != 0) return byName;
      final byLine = a.lineId.compareTo(b.lineId);
      if (byLine != 0) return byLine;
      return a.direction.index.compareTo(b.direction.index);
    });
    return StopDetail(stop: stop, lines: lines);
  }

  /// The stops of [lineId] (e.g. `73` or `N73`) in [direction], in calling
  /// order, each with its metres along the route shape (`stopS`). Null when
  /// no shape is stored for that line and direction.
  Future<RouteStops?> routeStops(
    Session session,
    String lineId,
    RouteDirection direction,
  ) async {
    ClientLimits.shared.admitNetworkData(session);
    final network = await NetworkIndex.shared.current(session);
    final route = network.route(normaliseLineId(lineId), direction);
    if (route == null) return null;
    final stops = <BusStop>[];
    final stopS = <double?>[];
    for (var i = 0; i < route.stopNaptanIds.length; i++) {
      final stop = network.stop(route.stopNaptanIds[i]);
      if (stop == null) continue;
      stops.add(stop);
      stopS.add(route.stopS[i]);
    }
    return RouteStops(
      lineId: route.lineId,
      direction: route.direction,
      version: route.version,
      stops: stops,
      stopS: stopS,
      terminusName: route.terminusName ?? '',
    );
  }

  /// Up to [limit] stops inside the box, nearest its centre first, each with
  /// the names of the lines calling at it. [limit] defaults to
  /// [defaultStopSummaries] and is capped at [maxStopSummaries]; zero or
  /// less gives none.
  ///
  /// Throws [InvalidBoundsException] for a box [stopsInBounds] would refuse.
  Future<List<StopSummary>> stopSummaries(
    Session session,
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int? limit,
  }) async {
    ClientLimits.shared.admit(session);
    _checkBounds(minLat, minLon, maxLat, maxLon);
    final wanted = limit ?? defaultStopSummaries;
    if (wanted <= 0) return [];
    final network = await NetworkIndex.shared.current(session);
    final stops = _nearestInBox(network, minLat, minLon, maxLat, maxLon);
    return [
      for (final stop in stops.take(math.min(wanted, maxStopSummaries)))
        StopSummary(stop: stop, lineNames: network.lineNamesAt(stop.naptanId)),
    ];
  }
}

void _checkBounds(double minLat, double minLon, double maxLat, double maxLon) =>
    checkBounds(
      minLat,
      minLon,
      maxLat,
      maxLon,
      maxLatSpan: NetworkEndpoint.maxLatSpan,
      maxLonSpan: NetworkEndpoint.maxLonSpan,
    );

/// The stops inside the box, nearest its centre first.
List<BusStop> _nearestInBox(
  NetworkSnapshot network,
  double minLat,
  double minLon,
  double maxLat,
  double maxLon,
) => nearestFirst(
  network.stops.where(
    (s) =>
        s.lat >= minLat &&
        s.lat <= maxLat &&
        s.lon >= minLon &&
        s.lon <= maxLon,
  ),
  (minLat + maxLat) / 2,
  (minLon + maxLon) / 2,
  latOf: (s) => s.lat,
  lonOf: (s) => s.lon,
  idOf: (s) => s.naptanId,
);
