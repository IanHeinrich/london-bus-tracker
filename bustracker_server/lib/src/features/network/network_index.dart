import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, stopArcLengths;
import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/rechecked_snapshot.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'route_shape_line.dart';

/// The static network held in memory, so lookups need not read every route
/// shape: lines, stops, each route's shape, stops and termini, the lines
/// calling at each stop, and stops' arc lengths along their routes.
///
/// One per process ([shared]). It reads a fingerprint of the network tables
/// at most once per [recheckEvery], and rebuilds only when that changes; the
/// refresher also [invalidate]s it after each run. There is no table of its
/// own.
class NetworkIndex {
  NetworkIndex({
    DateTime Function()? clock,
    Duration recheckEvery = const Duration(minutes: 1),
  }) : _snapshot = RecheckedSnapshot(
         read: _read,
         recheckEvery: recheckEvery,
         clock: clock ?? utcNow,
         failureMessage:
             'Network index kept its last build: reading the network failed',
       );

  /// The process's index. Tests may replace it.
  static NetworkIndex shared = NetworkIndex();

  /// How many route shapes are read per query when rebuilding, so the
  /// whole network (about 1,400 shapes) is read in pieces.
  static const int loadChunk = 200;

  final RecheckedSnapshot<NetworkSnapshot> _snapshot;

  /// How long a built index is used before the tables are checked again.
  Duration get recheckEvery => _snapshot.recheckEvery;

  /// The network as stored, at most [recheckEvery] out of date unless
  /// [invalidate]d.
  ///
  /// If reading the tables fails, the last index built is returned and the
  /// failure logged; with none built yet, the failure is thrown.
  Future<NetworkSnapshot> current(Session session) =>
      _snapshot.current(session);

  /// The index [current] would return without reading a table; null when
  /// it would read one.
  NetworkSnapshot? get warm => _snapshot.fresh;

  /// Makes the next [current] check the tables, as after a refresh.
  void invalidate() => _snapshot.invalidate();

  static Future<NetworkSnapshot> _read(
    Session session,
    NetworkSnapshot? previous,
  ) async {
    final rows = await session.db.unsafeQuery(_fingerprintQuery);
    final fingerprint = rows.first.map((cell) => '$cell').join('|');
    if (previous != null && previous.fingerprint == fingerprint) {
      return previous;
    }
    final lines = await BusLine.db.find(session);
    final stops = await BusStop.db.find(session);
    final shapes = <RouteShape>[];
    while (true) {
      final chunk = await RouteShape.db.find(
        session,
        orderBy: (t) => t.id,
        limit: loadChunk,
        offset: shapes.length,
      );
      shapes.addAll(chunk);
      if (chunk.length < loadChunk) break;
    }
    return NetworkSnapshot._(fingerprint, lines, stops, shapes);
  }
}

/// Every route shape's identity and termini, and each of the stop and line
/// tables' size and latest change: if none of these moved, nothing the
/// index holds did.
const String _fingerprintQuery = '''
SELECT
  (SELECT md5(COALESCE(string_agg(
     "lineId" || ' ' || "direction" || ' ' || "version" || ' ' ||
       COALESCE("terminusNaptanIds"::text, '-'),
     ',' ORDER BY "lineId", "direction"), ''))
   FROM route_shape),
  (SELECT COUNT(*) FROM bus_stop),
  (SELECT MAX("updatedAt") FROM bus_stop),
  (SELECT COUNT(*) FROM bus_line),
  (SELECT MAX("updatedAt") FROM bus_line)
''';

/// The network as one [NetworkIndex] build read it. Immutable, so it may be
/// held across awaits.
class NetworkSnapshot {
  NetworkSnapshot._(
    this.fingerprint,
    List<BusLine> lines,
    List<BusStop> stops,
    List<RouteShape> shapes,
  ) : lines = List.unmodifiable(lines.toList()..sort(_byRouteName)),
      // Lower-cased once here: search would otherwise lower-case every name
      // on every call.
      searchableStops = List.unmodifiable([
        for (final stop in stops) (stop.name.toLowerCase(), stop),
      ]) {
    for (final line in lines) {
      _lineNames[line.lineId] = line.name;
    }
    for (final stop in stops) {
      _stops[stop.naptanId] = stop;
    }
    for (final shape in shapes) {
      final route = IndexedRoute._(shape, _stops);
      _routes[_key(shape.lineId, shape.direction)] = route;
      for (final id in route.stopNaptanIds.toSet()) {
        (_routesAt[id] ??= []).add(route);
      }
    }
  }

  /// What the tables looked like when this was read.
  final String fingerprint;

  /// Every line, in route-number order ([compareRouteNames]).
  final List<BusLine> lines;

  /// Every stop with its name in lower case, in no particular order.
  final List<(String, BusStop)> searchableStops;

  final Map<String, String> _lineNames = {};
  final Map<String, BusStop> _stops = {};
  final Map<String, IndexedRoute> _routes = {};
  final Map<String, List<IndexedRoute>> _routesAt = {};

  /// The public route name of [lineId], e.g. `N73` for `n73`.
  String? lineName(String lineId) => _lineNames[lineId];

  /// The stop with [naptanId].
  BusStop? stop(String naptanId) => _stops[naptanId];

  /// The stop whose NaPTAN id is [naptanId] ignoring case, for what a rider
  /// types.
  BusStop? stopIgnoringCase(String naptanId) =>
      _stopsByUpperId[naptanId.toUpperCase()];

  late final Map<String, BusStop> _stopsByUpperId = {
    for (final stop in _stops.values) stop.naptanId.toUpperCase(): stop,
  };

  /// Every stop, in no particular order.
  Iterable<BusStop> get stops => _stops.values;

  /// Every stored route, in no particular order.
  Iterable<IndexedRoute> get routes => _routes.values;

  /// The stored route of [lineId] in [direction].
  IndexedRoute? route(String lineId, RouteDirection direction) =>
      _routes[_key(lineId, direction)];

  /// The routes calling at [naptanId], each once, in no particular order.
  List<IndexedRoute> routesAt(String naptanId) =>
      List.unmodifiable(_routesAt[naptanId] ?? const <IndexedRoute>[]);

  /// The public names of the lines calling at [naptanId], each once, in
  /// route-number order.
  List<String> lineNamesAt(String naptanId) => {
    for (final route in routesAt(naptanId))
      lineName(route.lineId) ?? route.lineId,
  }.toList()..sort(compareRouteNames);

  static String _key(String lineId, RouteDirection direction) =>
      '$lineId/${direction.name}';
}

/// One stored route shape: a line's stops in one direction, in calling
/// order, with where each lies along the line.
class IndexedRoute {
  IndexedRoute._(this.shape, Map<String, BusStop> stops)
    : stopNaptanIds = List.unmodifiable(shape.stopNaptanIds),
      terminusNaptanIds = switch (shape.terminusNaptanIds) {
        final ids? => Set.unmodifiable(ids),
        null => null,
      },
      _stops = stops;

  /// The row as stored; not to be changed.
  final RouteShape shape;

  String get lineId => shape.lineId;

  RouteDirection get direction => shape.direction;

  /// The shape's version, as in `RouteShape.version`.
  String get version => shape.version;

  /// NaPTAN ids of the stops in calling order.
  final List<String> stopNaptanIds;

  /// The last stops of the direction's scheduled routes; null until a
  /// refresh has filled them, when which stops end a timetabled short
  /// route is unknown.
  final Set<String>? terminusNaptanIds;

  final Map<String, BusStop> _stops;

  /// The arc length along the route's line of each of [stopNaptanIds], one
  /// for one, in metres; null for a stop the line does not pass, or every
  /// stop when the shape has no usable line. Worked out on first use.
  late final List<double?> stopS = _stopS();

  /// The name of the last stop, or its NaPTAN id if the stop is not stored;
  /// null when the route has no stops.
  String? get terminusName {
    if (stopNaptanIds.isEmpty) return null;
    final id = stopNaptanIds.last;
    return _stops[id]?.name ?? id;
  }

  List<double?> _stopS() {
    final line = routeLineOrNull(shape.points);
    if (line == null) return List.filled(stopNaptanIds.length, null);
    final placed = <int>[];
    final positions = <GeoPoint>[];
    for (var i = 0; i < stopNaptanIds.length; i++) {
      final stop = _stops[stopNaptanIds[i]];
      if (stop == null) continue;
      placed.add(i);
      positions.add(GeoPoint(stop.lat, stop.lon));
    }
    final arcLengths = stopArcLengths(line, positions);
    final result = List<double?>.filled(stopNaptanIds.length, null);
    for (var k = 0; k < placed.length; k++) {
      result[placed[k]] = arcLengths[k];
    }
    return List.unmodifiable(result);
  }
}

int _byRouteName(BusLine a, BusLine b) {
  final byName = compareRouteNames(a.name, b.name);
  return byName != 0 ? byName : a.lineId.compareTo(b.lineId);
}

final RegExp _routeName = RegExp(r'^([A-Za-z]*)(\d*)(.*)$');

/// Orders route names as riders expect: by letter prefix (none first), then
/// number, then any suffix. So 1, 2, ... 10, ... then C1, ... N73, ... SL1.
int compareRouteNames(String a, String b) {
  final ma = _routeName.firstMatch(a)!;
  final mb = _routeName.firstMatch(b)!;
  final prefix = ma[1]!.toUpperCase().compareTo(mb[1]!.toUpperCase());
  if (prefix != 0) return prefix;
  final number = (int.tryParse(ma[2]!) ?? -1).compareTo(
    int.tryParse(mb[2]!) ?? -1,
  );
  if (number != 0) return number;
  return ma[3]!.compareTo(mb[3]!);
}
