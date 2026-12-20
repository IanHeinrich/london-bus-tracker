import 'dart:async';
import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked/stacked.dart';

/// A starred line, in the direction it was starred in if one was chosen.
@immutable
class StarredRoute {
  const StarredRoute({required this.line, this.direction});

  final BusLine line;
  final RouteDirection? direction;
}

/// Adding a favourite past [FavouritesService.maxFavourites].
class FavouritesFullException implements Exception {
  const FavouritesFullException();
}

/// The rider's starred stops and routes, kept on the device only, as there
/// are no accounts, and held here once loaded. Nothing goes to the server.
///
/// They are stored under [storageKey] as one JSON object:
/// `{"stops": [StopSummary, …], "routes": [{"line": BusLine,
/// "direction": "inbound" | "outbound" | null}, …]}`, each model in its
/// protocol JSON, oldest first. At most [maxFavourites] are held, stops and
/// routes together, unreadable entries included; adding past that throws
/// [FavouritesFullException] and leaves the list as it was. An entry that
/// cannot be read (stored by a later version, say) is skipped but kept,
/// and written back untouched; a stored list that cannot be read at all
/// loads as empty and is kept under [unreadableKey] (or `.2`, `.3` … after
/// it, when that is taken) before anything overwrites it. Adding what is
/// already starred changes nothing, except that a route's new direction
/// replaces its old one in place. A change that cannot be stored is undone
/// and its error thrown.
///
/// Listeners are told when the list changes.
class FavouritesService with ListenableServiceMixin {
  FavouritesService({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  /// Where the list is stored.
  static const storageKey = 'favourites';

  /// Where a stored list that could not be read at all is kept, untouched,
  /// before the first change overwrites [storageKey]; a later one goes
  /// under the first free `favourites.unreadable.2`, `.3` …
  static const unreadableKey = 'favourites.unreadable';

  /// The most favourites held, stops and routes together.
  static const maxFavourites = 50;

  final Future<SharedPreferences> Function() _preferences;

  List<StopSummary>? _stops;
  List<StarredRoute>? _routes;
  Future<void>? _loading;

  /// Stored entries that could not be read, written back as they were.
  List<Object?> _unreadStops = const [];
  List<Object?> _unreadRoutes = const [];

  /// The stored list as it was, when it could not be read at all.
  String? _unreadable;

  /// Whether the list has loaded.
  bool get isLoaded => _stops != null;

  /// The starred stops, oldest first; empty until loaded.
  List<StopSummary> get stops => _stops ?? const [];

  /// The starred routes, oldest first; empty until loaded.
  List<StarredRoute> get routes => _routes ?? const [];

  bool isStopStarred(String naptanId) =>
      stops.any((summary) => summary.stop.naptanId == naptanId);

  bool isRouteStarred(String lineId) {
    final id = lineId.toLowerCase();
    return routes.any((route) => route.line.lineId.toLowerCase() == id);
  }

  /// Loads the list if it has not loaded, sharing a load in progress.
  Future<void> load() {
    if (isLoaded) return Future.value();
    return refresh();
  }

  /// Reads the list from the device again.
  Future<void> refresh() => _loading ??= _read().whenComplete(() {
    _loading = null;
  });

  /// Stars the stop [summary] describes.
  Future<void> addStop(StopSummary summary) async {
    await load();
    if (isStopStarred(summary.stop.naptanId)) return;
    _checkRoom();
    await _change(stops: [...stops, summary]);
  }

  /// Stars [line], in [direction] if given.
  Future<void> addRoute(BusLine line, {RouteDirection? direction}) async {
    await load();
    final id = line.lineId.toLowerCase();
    final starred = StarredRoute(line: line, direction: direction);
    final index = routes.indexWhere(
      (route) => route.line.lineId.toLowerCase() == id,
    );
    if (index >= 0) {
      await _change(routes: List.of(routes)..[index] = starred);
      return;
    }
    _checkRoom();
    await _change(routes: [...routes, starred]);
  }

  Future<void> removeStop(String naptanId) async {
    await load();
    if (!isStopStarred(naptanId)) return;
    await _change(
      stops: [
        for (final summary in stops)
          if (summary.stop.naptanId != naptanId) summary,
      ],
    );
  }

  Future<void> removeRoute(String lineId) async {
    await load();
    if (!isRouteStarred(lineId)) return;
    final id = lineId.toLowerCase();
    await _change(
      routes: [
        for (final route in routes)
          if (route.line.lineId.toLowerCase() != id) route,
      ],
    );
  }

  void _checkRoom() {
    final held =
        stops.length +
        routes.length +
        _unreadStops.length +
        _unreadRoutes.length;
    if (held >= maxFavourites) {
      throw const FavouritesFullException();
    }
  }

  /// Holds and stores the new list, putting the old one back if it cannot
  /// be stored. Entries that could not be read are written back as they
  /// were, and a stored list that could not be read at all is first kept
  /// under [unreadableKey].
  Future<void> _change({
    List<StopSummary>? stops,
    List<StarredRoute>? routes,
  }) async {
    final oldStops = _stops;
    final oldRoutes = _routes;
    _stops = List.unmodifiable(stops ?? this.stops);
    _routes = List.unmodifiable(routes ?? this.routes);
    try {
      final preferences = await _preferences();
      final unreadable = _unreadable;
      if (unreadable != null &&
          !await preferences.setString(
            _freeUnreadableKey(preferences),
            unreadable,
          )) {
        throw StateError('Unreadable favourites not kept');
      }
      final stored = await preferences.setString(storageKey, _encode());
      if (!stored) throw StateError('Favourites not stored');
      _unreadable = null;
    } on Object {
      _stops = oldStops;
      _routes = oldRoutes;
      rethrow;
    }
    notifyListeners();
  }

  /// [unreadableKey], or the first of `favourites.unreadable.2`, `.3` …
  /// not yet holding an earlier unreadable list.
  static String _freeUnreadableKey(SharedPreferences preferences) {
    if (!preferences.containsKey(unreadableKey)) return unreadableKey;
    var n = 2;
    while (preferences.containsKey('$unreadableKey.$n')) {
      n++;
    }
    return '$unreadableKey.$n';
  }

  Future<void> _read() async {
    final preferences = await _preferences();
    Object? raw;
    try {
      raw = preferences.get(storageKey);
    } on Object {
      raw = null;
    }
    final read = _decode(raw);
    _stops = List.unmodifiable(read.stops);
    _routes = List.unmodifiable(read.routes);
    _unreadStops = read.unreadStops;
    _unreadRoutes = read.unreadRoutes;
    _unreadable = read.unreadable;
    notifyListeners();
  }

  String _encode() => jsonEncode({
    'stops': [for (final summary in stops) summary.toJson(), ..._unreadStops],
    'routes': [
      for (final route in routes)
        {'line': route.line.toJson(), 'direction': route.direction?.name},
      ..._unreadRoutes,
    ],
  });

  /// The entries stored in [raw], one at a time: those that can be read,
  /// and those that cannot, kept as they were. A [raw] that is not the
  /// stored object at all comes back as [unreadable].
  static ({
    List<StopSummary> stops,
    List<StarredRoute> routes,
    List<Object?> unreadStops,
    List<Object?> unreadRoutes,
    String? unreadable,
  })
  _decode(Object? raw) {
    final stops = <StopSummary>[];
    final routes = <StarredRoute>[];
    final unreadStops = <Object?>[];
    final unreadRoutes = <Object?>[];
    ({
      List<StopSummary> stops,
      List<StarredRoute> routes,
      List<Object?> unreadStops,
      List<Object?> unreadRoutes,
      String? unreadable,
    })
    result([String? unreadable]) => (
      stops: stops,
      routes: routes,
      unreadStops: unreadStops,
      unreadRoutes: unreadRoutes,
      unreadable: unreadable,
    );

    if (raw == null) return result();
    if (raw is! String) return result('$raw');
    final Object? json;
    try {
      json = jsonDecode(raw);
    } on Object {
      return result(raw);
    }
    if (json is! Map<String, dynamic>) return result(raw);
    final storedStops = json['stops'] ?? const <Object?>[];
    final storedRoutes = json['routes'] ?? const <Object?>[];
    if (storedStops is! List || storedRoutes is! List) return result(raw);

    for (final entry in storedStops) {
      try {
        stops.add(StopSummary.fromJson(entry as Map<String, dynamic>));
      } on Object {
        unreadStops.add(entry);
      }
    }
    for (final entry in storedRoutes) {
      try {
        final route = entry as Map<String, dynamic>;
        final direction = route['direction'] as String?;
        final known = RouteDirection.values.asNameMap()[direction];
        if (direction != null && known == null) {
          throw FormatException('Unknown direction $direction');
        }
        routes.add(
          StarredRoute(
            line: BusLine.fromJson(route['line'] as Map<String, dynamic>),
            direction: known,
          ),
        );
      } on Object {
        unreadRoutes.add(entry);
      }
    }
    return result();
  }
}
