import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, distanceMetres, earthRadiusMetres;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/install_service.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:stacked/stacked.dart';

/// One stop in the Nearby list, [metres] from the rider (null when the
/// list is around the map centre instead).
@immutable
class NearbyStop {
  const NearbyStop(this.summary, this.metres);

  final StopSummary summary;
  final double? metres;

  BusStop get stop => summary.stop;
}

/// Home: the stops nearest the rider, or nearest the map centre while their
/// location is not available, and their favourites.
///
/// The list is asked for again when its origin moves
/// [LocationSource.distanceFilterMetres] or more, or switches between the
/// rider and the map centre ([mapCentre], which the map moves when its
/// camera rests). While something is open beside it, in the first of a
/// wide window's two columns, the list holds still, so the stop just
/// chosen stays in it as the camera goes there; it follows again once
/// Nearby is the only column.
///
/// On a wide window, while the list is on screen ([showTimes]), the next
/// arrivals at the favourite stops and the listed stops come from one
/// [StopsFeed] that lasts as long as the sheet: favourites first, each
/// stop once, at most [ArrivalsService.maxBatch], from once both lists
/// have loaded (or failed to). A list that moves or re-sorts changes the
/// feed's set, not its cadence. Each stop keeps its last answer until a
/// later one replaces it, or until it leaves the list; one the server
/// could not answer, or a failed call with nothing held, leaves its row
/// plain. Hidden, the feed pauses and keeps its answers for when the list
/// shows again.
class NearbySheetModel extends BaseViewModel {
  NearbySheetModel({
    required this.mapCentre,
    LocationService? location,
    NetworkService? network,
    FavouritesService? favourites,
    MapFocusService? focus,
    InstallService? install,
    ArrivalsService? arrivals,
  }) : _location = location ?? locator<LocationService>(),
       _network = network ?? locator<NetworkService>(),
       _favourites = favourites ?? locator<FavouritesService>(),
       _focus = focus ?? locator<MapFocusService>(),
       _install = install ?? locator<InstallService>(),
       _arrivals = arrivals ?? locator<ArrivalsService>();

  /// Where the map's camera last rested.
  final ValueListenable<LatLng> mapCentre;

  final LocationService _location;
  final NetworkService _network;
  final FavouritesService _favourites;
  final MapFocusService _focus;
  final InstallService _install;
  final ArrivalsService _arrivals;

  /// How far from the origin the list looks, each way.
  static const radiusMetres = 800.0;

  /// The most stops listed.
  static const limit = 10;

  /// Metres in a degree of latitude, or of longitude at the equator.
  static const _metresPerDegree = earthRadiusMetres * math.pi / 180;

  List<NearbyStop> _stops = const [];
  bool _failed = false;
  bool _loaded = false;
  LatLng? _origin;
  bool _fromRider = false;
  int _loads = 0;

  bool _timesWanted = false;

  /// Whether the favourites have loaded or failed to, so the first call
  /// for times covers them with the list.
  bool _favouritesTried = false;

  /// The times of the stops in [_batch], for as long as the sheet is up,
  /// asked for only while [timesShown].
  StopsFeed? _timesFeed;

  /// What the rider's location allows, which decides the card shown.
  LocationStatus get locationStatus => _location.status;

  /// How long a first fix may take before Nearby says it cannot find the
  /// rider yet. It goes on listening.
  static const findingPatience = Duration(seconds: 20);

  /// Whether the location is allowed and its first fix is on its way.
  bool get findingLocation => _location.isFinding;

  /// Whether that has taken longer than [findingPatience].
  bool get findingSlow => _findingSlow;
  bool _findingSlow = false;
  Timer? _findingTimer;

  /// Starts or ends the wait for a first fix with the location's state.
  void _syncFinding() {
    if (!_location.isFinding) {
      _findingTimer?.cancel();
      _findingTimer = null;
      _findingSlow = false;
      return;
    }
    if (_findingTimer != null || _findingSlow) return;
    _findingTimer = Timer(findingPatience, () {
      _findingTimer = null;
      _findingSlow = true;
      if (!disposed) notifyListeners();
    });
  }

  /// Whether the list is around the rider rather than the map centre.
  bool get fromRider => _fromRider;

  /// The stops nearest first.
  List<NearbyStop> get stops => _stops;

  /// Whether the first list is still on its way.
  bool get isLoading => !_loaded && !_failed;

  /// Whether the last list could not be loaded.
  bool get failed => _failed;

  List<StopSummary> get favouriteStops => _favourites.stops;
  List<StarredRoute> get favouriteRoutes => _favourites.routes;

  /// The latest arrivals at [naptanId], or null while none are held or the
  /// server could not answer for it.
  StopTimes? timesAt(String naptanId) => _timesFeed?.timesAt(naptanId);

  /// How often the times are asked for, as the server paces them.
  Duration get timesInterval =>
      _timesFeed?.interval ?? ArrivalsService.minNearbyInterval;

  /// Whether the list is on screen with its arrival times.
  bool get timesShown => _timesWanted;

  /// Ticks once a second, for counting the times down.
  Listenable get seconds => _arrivals.seconds;

  /// The stops whose times are asked for: the favourites, then the listed
  /// stops unless the list failed to load, each once, at most
  /// [ArrivalsService.maxBatch].
  List<String> get _batch {
    final seen = <String>{};
    return [
      for (final summary in _favourites.stops)
        if (seen.add(summary.stop.naptanId)) summary.stop.naptanId,
      if (!_failed)
        for (final stop in _stops)
          if (seen.add(stop.stop.naptanId)) stop.stop.naptanId,
    ].take(ArrivalsService.maxBatch).toList();
  }

  /// How the browser lets the rider install the app.
  InstallState get installState => _install.state;

  /// Whether to offer installing the app. One card at a time: the location
  /// question comes first.
  bool get showInstallCard =>
      _install.showCard &&
      _location.status != LocationStatus.unknown &&
      _location.status != LocationStatus.rationale;

  void onReady() {
    _timesFeed = _arrivals.watchStopSet()..addListener(notifyListeners);
    _location.addListener(_onOriginChanged);
    _favourites.addListener(_onFavouritesChanged);
    _install.addListener(notifyListeners);
    mapCentre.addListener(_onOriginChanged);
    _focus.addListener(_onFocusChanged);
    unawaited(_location.start());
    unawaited(
      _favourites.load().catchError((Object _) {}).then((_) {
        _favouritesTried = true;
        if (!disposed) _syncTimes();
      }),
    );
    unawaited(_install.start());
    _onOriginChanged();
  }

  /// Whether the list is on screen on a wide window, which shows the
  /// arrival times and keeps them current. Told as the window or the
  /// sheet's visibility changes, which is during a build, so the feed
  /// starts or stops asking in a microtask, out of the build.
  void showTimes(bool shown) {
    if (shown == _timesWanted) return;
    _timesWanted = shown;
    scheduleMicrotask(() {
      if (!disposed) _timesFeed?.active = _timesWanted;
    });
  }

  void _onFavouritesChanged() {
    _syncTimes();
    notifyListeners();
  }

  /// Watches the stops in [_batch], once the favourites and the list have
  /// both loaded or failed to.
  void _syncTimes() {
    final ready = _favouritesTried && (_loaded || _failed);
    _timesFeed?.stops = ready ? _batch : const <String>[];
  }

  void openStop(String naptanId) =>
      _focus.openFrom(const NearbyFocus(), StopFocus(naptanId));

  /// Opens [route] in its starred direction, outbound if none.
  void openRoute(StarredRoute route) => _focus.openFrom(
    const NearbyFocus(),
    RouteFocus(route.line.lineId, route.direction ?? RouteDirection.outbound),
  );

  Future<void> useMyLocation() => _location.request();

  Future<void> notNow() => _location.dismissRationale();

  Future<void> openSettings() => _location.openSettings();

  Future<void> install() => _install.install();

  Future<void> notNowInstall() => _install.dismiss();

  void retry() {
    _failed = false;
    notifyListeners();
    unawaited(_load(_origin ?? mapCentre.value, fromRider: _fromRider));
  }

  /// Nearby the only column again: follows the origin from where it is.
  void _onFocusChanged() {
    if (!disposed && !_focus.canPop) _onOriginChanged();
  }

  void _onOriginChanged() {
    _syncFinding();
    final position = _location.position;
    final origin = position ?? mapCentre.value;
    final fromRider = position != null;
    final last = _origin;
    // Held still while something is open beside it.
    final held = _focus.canPop;
    if (last == null ||
        (!held &&
            (fromRider != _fromRider ||
                _metres(last, origin) >=
                    LocationSource.distanceFilterMetres))) {
      unawaited(_load(origin, fromRider: fromRider));
    }
    notifyListeners();
  }

  Future<void> _load(LatLng origin, {required bool fromRider}) async {
    final load = ++_loads;
    _origin = origin;
    _fromRider = fromRider;
    const latSpan = radiusMetres / _metresPerDegree;
    final lonSpan =
        radiusMetres /
        (_metresPerDegree * math.cos(origin.latitude * math.pi / 180));
    final List<StopSummary> summaries;
    try {
      summaries = await _network.stopSummaries(
        math.max(origin.latitude - latSpan, -90),
        math.max(origin.longitude - lonSpan, -180),
        math.min(origin.latitude + latSpan, 90),
        math.min(origin.longitude + lonSpan, 180),
        limit: limit,
      );
    } on Object {
      if (load != _loads || disposed) return;
      _failed = true;
      _syncTimes();
      notifyListeners();
      return;
    }
    if (load != _loads || disposed) return;
    final stops = [
      for (final summary in summaries)
        (summary, _metres(origin, LatLng(summary.stop.lat, summary.stop.lon))),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    _stops = [
      for (final (summary, metres) in stops)
        NearbyStop(summary, fromRider ? metres : null),
    ];
    _loaded = true;
    _failed = false;
    _syncTimes();
    notifyListeners();
  }

  static double _metres(LatLng a, LatLng b) => distanceMetres(
    GeoPoint(a.latitude, a.longitude),
    GeoPoint(b.latitude, b.longitude),
  );

  @override
  void dispose() {
    _findingTimer?.cancel();
    _location.removeListener(_onOriginChanged);
    _favourites.removeListener(_onFavouritesChanged);
    _timesFeed
      ?..removeListener(notifyListeners)
      ..close();
    _install.removeListener(notifyListeners);
    mapCentre.removeListener(_onOriginChanged);
    _focus.removeListener(_onFocusChanged);
    super.dispose();
  }
}
