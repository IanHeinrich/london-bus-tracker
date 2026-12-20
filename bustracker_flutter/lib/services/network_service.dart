import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';

/// The static network from the server: stops, the lines at them, routes'
/// stop lists and the line list, plus a line's live buses.
///
/// Network data changes about weekly, so answers are kept for the run in
/// small caches, the least recently used going first. Concurrent asks for
/// the same thing share one request, and a failed request is not kept, so
/// the next ask tries again. [lineVehicles] is live and never cached.
///
/// Every call goes through [ApiService.request], so the server's limits
/// hold it off as they do elsewhere.
class NetworkService {
  NetworkService({ApiService? api}) : _api = api ?? locator<ApiService>();

  final ApiService _api;

  Client get _client => _api.client;

  /// The most stops and routes kept each.
  static const maxCached = 100;

  /// The most stop boxes kept.
  static const maxCachedBoxes = 20;

  final _stops = _Cache<String, StopDetail?>(maxCached);
  final _routes = _Cache<(String, RouteDirection), RouteStops?>(maxCached);
  final _boxes = _Cache<String, List<StopSummary>>(maxCachedBoxes);
  final _inBounds = _Cache<String, StopsInBounds>(maxCachedBoxes);
  Future<List<BusLine>>? _lines;

  /// The stop [naptanId] with the lines calling at it, or null for an
  /// unknown stop. [tellRider] as [ApiService.request].
  Future<StopDetail?> stop(String naptanId, {bool tellRider = true}) =>
      _stops.get(
        naptanId,
        () => _api.request(
          () => _client.network.stop(naptanId),
          group: CallGroup.network,
          tellRider: tellRider,
        ),
      );

  /// The stops of [lineId] in [direction] in calling order, or null when
  /// the server has no shape for it. [tellRider] as [ApiService.request].
  Future<RouteStops?> routeStops(
    String lineId,
    RouteDirection direction, {
    bool tellRider = true,
  }) => _routes.get(
    (lineId, direction),
    () => _api.request(
      () => _client.network.routeStops(lineId, direction),
      group: CallGroup.network,
      tellRider: tellRider,
    ),
  );

  /// Up to [limit] stops in the box, nearest its centre first (the server's
  /// default count when null). Throws [InvalidBoundsException] for a box
  /// the server refuses.
  Future<List<StopSummary>> stopSummaries(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon, {
    int? limit,
  }) => _boxes.get(
    '$minLat,$minLon,$maxLat,$maxLon,$limit',
    () => _api.request(
      () => _client.network.stopSummaries(
        minLat,
        minLon,
        maxLat,
        maxLon,
        limit: limit,
      ),
    ),
  );

  /// Every stop in the box, nearest its centre first, up to the server's
  /// cap (1000), and whether any were left out. Throws
  /// [InvalidBoundsException] for a box the server refuses.
  Future<StopsInBounds> stopsInBounds(
    double minLat,
    double minLon,
    double maxLat,
    double maxLon,
  ) => _inBounds.get(
    '$minLat,$minLon,$maxLat,$maxLon',
    () => _api.request(
      () => _client.network.stopsInBounds(minLat, minLon, maxLat, maxLon),
    ),
  );

  /// Every line, in route-number order.
  Future<List<BusLine>> lines() {
    final held = _lines;
    if (held != null) return held;
    final pending = _lines = _api.request(
      _client.network.lines,
      group: CallGroup.network,
    );
    pending.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_lines, pending)) _lines = null;
      },
    );
    return pending;
  }

  /// Every live bus on [lineId], wherever it is.
  Future<LiveSnapshot> lineVehicles(String lineId) =>
      _api.request(() => _client.live.lineVehicles(lineId));
}

/// Answers by key, at most [capacity] of them, least recently used first
/// out. A pending answer is shared; a failed one is dropped.
class _Cache<K, V> {
  _Cache(this.capacity);

  final int capacity;
  final _entries = <K, Future<V>>{};

  Future<V> get(K key, Future<V> Function() load) {
    final held = _entries.remove(key);
    if (held != null) {
      _entries[key] = held;
      return held;
    }
    final pending = load();
    _entries[key] = pending;
    while (_entries.length > capacity) {
      _entries.remove(_entries.keys.first);
    }
    pending.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_entries[key], pending)) _entries.remove(key);
      },
    );
    return pending;
  }
}
