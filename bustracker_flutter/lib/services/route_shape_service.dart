import 'dart:async';
import 'dart:collection';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show BundleStop, GeoPoint, MonotonicClock, SimplifiedRoute, simplifyRoute;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:bustracker_flutter/services/isolate_run.dart';
import 'package:bustracker_flutter/services/keyed_loader.dart';
import 'package:bustracker_flutter/services/route_shape_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Route shapes per (line, direction), simplified for drawing.
///
/// Line ids are taken in any case and kept lower-case, as the server and
/// the live stream's line ids are once lower-cased.
///
/// Each shape is asked for once per run, the first time a bus on it needs
/// it, sending the version stored on the device: the server answers null
/// when that version is current, and the stored copy is used. Concurrent
/// asks for one shape share one request, and a shape that loaded (or that
/// the server has none of) is not asked for again this run.
///
/// A shape that could not be loaded, with no stored copy, is not asked for
/// again for [firstRetryDelay], doubling with each failure up to
/// [maxRetryDelay]. Every call goes through [ApiService.request]; a call
/// turned away as busy ([RateLimitedException]) is not such a failure, and
/// is asked again the next time it is wanted, once the hold-off is over.
///
/// [RouteShapeStore] keeps the shapes on the device. The points stored are
/// the server's, not the simplified ones: the server measures `s` along its
/// own line, and [simplifyRoute] needs that line to map `s` onto the
/// simplified one. Work on a long shape runs on another isolate
/// ([runForPoints]).
///
/// Next to each shape it keeps the line's stops in that direction
/// ([stops]), from the server's stop list for the route (`routeStops`, the
/// list the route sheet shows): asked for once per run in the same way,
/// waiting after a failure in the same way, and made into one [LineStops]
/// that is handed out as the same instance from then on. They are kept
/// here rather than in `NetworkService`'s small cache, which the stops of
/// every line on the map would otherwise flush. Stops measured along
/// another version of the shape than the one loaded are not used.
class RouteShapeService {
  RouteShapeService({
    ApiService? api,
    Future<SharedPreferences> Function()? preferences,
    MonotonicClock? clock,
  }) : _api = api ?? locator<ApiService>(),
       _store = RouteShapeStore(preferences: preferences),
       _clock = clock ?? MonotonicClock();

  final ApiService _api;

  Client get _client => _api.client;
  final RouteShapeStore _store;
  final MonotonicClock _clock;

  /// How long a failed shape is left before it is asked for again, at
  /// first and at most.
  static const firstRetryDelay = Duration(seconds: 30);
  static const maxRetryDelay = Duration(minutes: 10);

  late final _shapes = KeyedLoader<_Key, SimplifiedRoute>(
    clock: _clock,
    firstRetryDelay: firstRetryDelay,
    maxRetryDelay: maxRetryDelay,
  );
  late final _stops = KeyedLoader<_Key, LineStops>(
    clock: _clock,
    firstRetryDelay: firstRetryDelay,
    maxRetryDelay: maxRetryDelay,
  );

  /// The version of each settled shape, which its stops must match.
  final _shapeVersions = <_Key, String>{};

  static _Key _key(String lineId, RouteDirection direction) =>
      (lineId.toLowerCase(), direction);

  /// The shape of [lineId] in [direction] if it has loaded this run.
  SimplifiedRoute? cached(String lineId, RouteDirection direction) =>
      _shapes.settled(_key(lineId, direction));

  /// Whether asking for the shape of [lineId] in [direction] now would not
  /// fetch it: it is settled, loading, or failed too recently.
  bool isKnown(String lineId, RouteDirection direction) =>
      _shapes.isKnown(_key(lineId, direction));

  /// The most requests to the server at once; the rest wait their turn.
  static const maxInFlight = 6;

  /// The most shapes asked for in the background at once, and how many
  /// more each second allows, so the buses all over Nearby do not spend
  /// the server's per-client allowance in one go. Stop lists, which only
  /// make buses pause, have half that allowance of their own, so they do
  /// not hold up the shapes.
  static const backgroundBurst = 20;
  static const backgroundPerSecond = 1.0;

  int _inFlight = 0;
  final _queue = Queue<Completer<void>>();

  late final _shapeAllowance = _Allowance(
    backgroundBurst.toDouble(),
    backgroundPerSecond,
  );
  late final _stopsAllowance = _Allowance(
    backgroundBurst / 2,
    backgroundPerSecond / 2,
  );

  /// Runs [call] once fewer than [maxInFlight] requests are under way.
  Future<T> _limited<T>(Future<T> Function() call) async {
    if (_inFlight >= maxInFlight) {
      final turn = Completer<void>();
      _queue.add(turn);
      await turn.future;
    } else {
      _inFlight++;
    }
    try {
      return await call();
    } finally {
      if (_queue.isNotEmpty) {
        _queue.removeFirst().complete();
      } else {
        _inFlight--;
      }
    }
  }

  /// The shape of [lineId] in [direction], or null when the server has none
  /// or it could not be loaded.
  ///
  /// Asked for in the [background] (a bus to animate, not a line to draw),
  /// a shape not yet loading is asked for only while the background
  /// allowance lasts ([backgroundBurst], [backgroundPerSecond]); past it
  /// the answer is null at once, with nothing recorded, so the next ask
  /// tries again.
  Future<SimplifiedRoute?> shape(
    String lineId,
    RouteDirection direction, {
    bool background = false,
  }) {
    final key = _key(lineId, direction);
    return _shapes.get(
      key,
      () => _load(key),
      mayStart: background ? () => _shapeAllowance.take(_clock.now()) : null,
    );
  }

  /// The stops of [lineId] in [direction] if they have loaded this run.
  LineStops? cachedStops(String lineId, RouteDirection direction) =>
      _stops.settled(_key(lineId, direction));

  /// Whether asking for the stops of [lineId] in [direction] now would not
  /// fetch them: they are settled, loading, or failed too recently.
  bool areStopsKnown(String lineId, RouteDirection direction) =>
      _stops.isKnown(_key(lineId, direction));

  /// The stops of [lineId] in [direction], or null when the server has none
  /// or they could not be loaded. Never throws. In the [background], as
  /// [shape].
  Future<LineStops?> stops(
    String lineId,
    RouteDirection direction, {
    bool background = false,
  }) {
    final key = _key(lineId, direction);
    return _stops.get(
      key,
      () => _loadStops(key),
      mayStart: background ? () => _stopsAllowance.take(_clock.now()) : null,
    );
  }

  Future<LineStops?> _loadStops(_Key key) async {
    final found = await _limited(
      () => _api.request(
        () => _client.network.routeStops(key.$1, key.$2),
        group: CallGroup.network,
        tellRider: false,
      ),
    );
    final shapeVersion = _shapeVersions[key];
    if (found == null ||
        (shapeVersion != null && found.version != shapeVersion)) {
      return null;
    }
    return LineStops.of(found);
  }

  /// How long until the shape of [lineId] in [direction] may be asked for
  /// again after failing to load; null when it has not failed or may be
  /// asked for now.
  Duration? shapeRetryIn(String lineId, RouteDirection direction) =>
      _shapes.retryIn(_key(lineId, direction));

  /// How long until the stops of [lineId] in [direction] may be asked for
  /// again after failing to load; null when they have not failed or may be
  /// asked for now.
  Duration? stopsRetryIn(String lineId, RouteDirection direction) =>
      _stops.retryIn(_key(lineId, direction));

  /// Loads the shape [key] for [_shapes]: throws when it could not be
  /// loaded and no stored copy stands in.
  Future<SimplifiedRoute?> _load(_Key key) async {
    final (lineId, direction) = key;
    final stored = await _store.read(lineId, direction);

    final RouteShape? fresh;
    try {
      fresh = await _limited(
        () => _api.request(
          () => _client.network.routeShape(
            lineId,
            direction,
            knownVersion: stored?.version,
          ),
          group: CallGroup.network,
          tellRider: false,
        ),
      );
    } on Object {
      if (stored == null) rethrow;
      // Use the stored copy for this run.
      return _noteVersion(
        key,
        await _simplifyOff(stored.points),
        stored.version,
      );
    }

    SimplifiedRoute? route;
    String? encoded;
    var version = fresh?.version ?? stored?.version;
    if (fresh != null) {
      (route, encoded) = await _prepareFresh(fresh.points, fresh.version);
    } else if (stored != null) {
      route = await _simplifyOff(stored.points);
      // A stored copy that gives no route is not trusted: the server's own
      // copy is asked for whole instead.
      if (route == null) {
        final whole = await _refetch(lineId, direction);
        if (whole == null) return null;
        (route, encoded) = await _prepareFresh(whole.points, whole.version);
        version = whole.version;
      }
    } else {
      return null;
    }
    await _store.write(lineId, direction, encoded);
    return _noteVersion(key, route, version);
  }

  /// The server's whole shape of [lineId] in [direction], asked for with no
  /// known version; null when it has none or the ask fails.
  Future<RouteShape?> _refetch(String lineId, RouteDirection direction) async {
    try {
      return await _limited(
        () => _api.request(
          () => _client.network.routeShape(lineId, direction),
          group: CallGroup.network,
          tellRider: false,
        ),
      );
    } on Object {
      return null;
    }
  }

  /// Notes [route] as the shape [key] at [version], dropping stops already
  /// held for another version of it, and returns it.
  SimplifiedRoute? _noteVersion(
    _Key key,
    SimplifiedRoute? route,
    String? version,
  ) {
    if (route != null && version != null) {
      _shapeVersions[key] = version;
      final stops = _stops.settled(key);
      if (stops != null && stops.version != version) _stops.settle(key, null);
    }
    return route;
  }

  static Future<SimplifiedRoute?> _simplifyOff(List<GeoPoint> points) =>
      runForPoints(points.length, () => _simplify(points));

  /// The server's [raw] points (latitude, longitude, …) simplified, and
  /// encoded with [version] for storing.
  static Future<(SimplifiedRoute?, String)> _prepareFresh(
    List<double> raw,
    String version,
  ) => runForPoints(raw.length ~/ 2, () {
    final points = _pointsOf(raw);
    return (_simplify(points), StoredShape(version, points).encode());
  });

  static List<GeoPoint> _pointsOf(List<double> points) => [
    for (var i = 0; i + 1 < points.length; i += 2)
      GeoPoint(points[i], points[i + 1]),
  ];

  static SimplifiedRoute? _simplify(List<GeoPoint> points) {
    try {
      return simplifyRoute(points);
    } on ArgumentError {
      return null;
    }
  }
}

/// A lower-case line id and a direction.
typedef _Key = (String, RouteDirection);

/// One line's stops in one direction, as the map uses them.
class LineStops {
  LineStops._(this.version, this.bundleStops, this.arcLengths);

  /// [stops] as the map uses them.
  factory LineStops.of(RouteStops stops) => LineStops._(
    stops.version,
    List.unmodifiable([
      for (final stop in stops.stops)
        BundleStop(stop.naptanId, GeoPoint(stop.lat, stop.lon)),
    ]),
    arcLengthsOf(stops.stopS),
  );

  /// Stops closer than this along the line are paused at as one: the
  /// drawn bus would ease out of one and straight into the next.
  static const mergeMetres = 10.0;

  /// The version of the shape the stops were placed along
  /// (`RouteStops.version`, as `RouteShape.version`).
  final String version;

  /// The stops in calling order, for drawing the roads lines share.
  final List<BundleStop> bundleStops;

  /// Where the drawn bus pauses: metres along the server's (unsimplified)
  /// line, the line `LiveVehicle.s` is measured on, in ascending order.
  final List<double> arcLengths;

  /// The server's [stopS] (`RouteStops.stopS`) without the stops it could
  /// not place, and with each stop less than [mergeMetres] past the last one
  /// kept left out.
  ///
  /// The server works [stopS] out as `stopArcLengths` over the same points
  /// the app simplifies the shape from, and the stops' positions.
  static List<double> arcLengthsOf(List<double?> stopS) {
    final kept = <double>[];
    for (final s in stopS) {
      if (s == null) continue;
      if (kept.isNotEmpty && s - kept.last < mergeMetres) continue;
      kept.add(s);
    }
    return List.unmodifiable(kept);
  }
}

/// Background asks: up to [burst] at once, refilled at [perSecond].
class _Allowance {
  _Allowance(this.burst, this.perSecond) : _tokens = burst;

  final double burst;
  final double perSecond;
  double _tokens;
  DateTime? _at;

  /// Takes one ask at [now]; false when the allowance is spent.
  bool take(DateTime now) {
    final at = _at;
    if (at != null) {
      final seconds = now.difference(at).inMicroseconds / 1e6;
      _tokens = (_tokens + seconds * perSecond).clamp(0, burst);
    }
    _at = now;
    if (_tokens < 1) return false;
    _tokens--;
    return true;
  }
}
