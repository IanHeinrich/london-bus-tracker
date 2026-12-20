import 'dart:async';
import 'dart:convert';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked/stacked.dart';

/// A traffic camera at one of its passes along a route: where along the
/// route it is ([at]), the camera, and how far [metres] it is past the
/// point asked about (negative just behind it).
typedef CameraAhead = ({RouteCamera at, TrafficCamera camera, double metres});

/// TfL's traffic cameras from the server: the list of working ones, those
/// along a route, and whether the rider wants them on the map at all
/// ([shown], kept on the device, on by default).
///
/// The list is asked for when first wanted ([load]), and again at most
/// every [refreshEvery] while the app is used, sending the version held:
/// the server answers null when that version is current, and the stored
/// copy is used. A failed ask is not repeated for [retryDelay]; one turned
/// away as busy is asked again the next time.
///
/// A route's cameras ([alongRoute]) are kept for the run per line and
/// direction, and asked for again only when the route's shape or the
/// camera list has a new version. A failure waits [retryDelay] as the list
/// does, and listeners are told when it is over, so whoever still wants the
/// route's cameras asks again.
///
/// Every call goes through [ApiService.request] in the network group, in
/// the background: a busy server says nothing to the rider about cameras.
///
/// Named for TfL's cameras, not flutter_map's `MapCamera`.
class TrafficCameraService with ListenableServiceMixin {
  TrafficCameraService({
    ApiService? api,
    Future<SharedPreferences> Function()? preferences,
    MonotonicClock? clock,
  }) : _api = api ?? locator<ApiService>(),
       _preferences = preferences ?? SharedPreferences.getInstance,
       _clock = clock ?? MonotonicClock();

  final ApiService _api;
  final Future<SharedPreferences> Function() _preferences;
  final MonotonicClock _clock;

  Client get _client => _api.client;

  /// Where the rider's on or off is stored.
  static const shownKey = 'trafficCameras/shown';

  /// Where the list and its version are stored.
  static const listKey = 'trafficCameras/list';

  /// How long after a failed ask the same thing is asked for again.
  static const retryDelay = Duration(seconds: 30);

  /// How far ahead of a bus a camera counts as ahead of it, and how far
  /// behind it still does, so one it is passing is not dropped, in metres.
  static const aheadWithin = 1500.0;
  static const aheadBehind = 30.0;

  /// The same for a stuck bus: the camera that may show why it is not
  /// moving can be just behind it or well ahead, in metres.
  static const stuckBehind = 150.0;
  static const stuckAhead = 400.0;

  bool _shown = true;
  List<TrafficCamera> _cameras = const [];
  Map<String, TrafficCamera> _byId = const {};
  String? _version;
  String? _clipsBaseUrl;

  /// Reading the device's stored list and choice, once.
  Future<void>? _stored;

  /// When the server last answered for the list, on the monotonic clock.
  DateTime? _loadedAt;
  Future<void>? _loading;
  DateTime? _retryAt;

  final _routes = <(String, RouteDirection), RouteCameras?>{};
  final _routeLoading = <(String, RouteDirection), Future<RouteCameras?>>{};
  final _routeRetryAt = <(String, RouteDirection), DateTime>{};
  final _routeRetries = <(String, RouteDirection), Timer>{};

  /// Whether the rider wants traffic cameras on the map and in the sheets.
  bool get shown => _shown;

  /// Every working camera, as last answered; empty until loaded. The same
  /// list until a new version comes.
  List<TrafficCamera> get cameras => _cameras;

  /// Where the 10 s clips are served from, or null when the server has
  /// clips off: then none is offered.
  String? get clipsBaseUrl => _clipsBaseUrl;

  /// The camera [cameraId] if it is in the list.
  TrafficCamera? byId(String cameraId) => _byId[cameraId];

  /// How often at most the list is asked for again while the app is used.
  static const refreshEvery = Duration(minutes: 30);

  /// Reads the stored list and choice, then asks the server for the list
  /// unless it answered within [refreshEvery] or an ask failed within
  /// [retryDelay]. The map calls it as the rider moves it or changes what
  /// is focused, so a run that started on a bad answer comes right. Never
  /// throws.
  Future<void> load() async {
    await (_stored ??= _readStored());
    final loadedAt = _loadedAt;
    if (loadedAt != null && _clock.now().difference(loadedAt) < refreshEvery) {
      return;
    }
    final retryAt = _retryAt;
    if (retryAt != null && _clock.now().isBefore(retryAt)) return;
    await (_loading ??= _ask().whenComplete(() => _loading = null));
  }

  Future<void> _readStored() async {
    try {
      final preferences = await _preferences();
      final shown = preferences.getBool(shownKey);
      if (shown != null) _shown = shown;
      final stored = preferences.getString(listKey);
      if (stored != null && _version == null) {
        final json = jsonDecode(stored);
        if (json is Map<String, dynamic>) _take(CameraList.fromJson(json));
      }
    } on Object {
      // Nothing stored that can be read: the server's list will do.
    }
    notifyListeners();
  }

  Future<void> _ask() async {
    final CameraList? fresh;
    try {
      fresh = await _api.request(
        () => _client.cameras.all(knownVersion: _version),
        group: CallGroup.network,
        tellRider: false,
      );
    } on RateLimitedException {
      // Held off for the server: asked again the next time it is wanted.
      return;
    } on Object {
      _retryAt = _clock.now().add(retryDelay);
      return;
    }
    _loadedAt = _clock.now();
    _retryAt = null;
    if (fresh == null) return;
    _take(fresh);
    notifyListeners();
    try {
      await (await _preferences()).setString(
        listKey,
        jsonEncode(fresh.toJson()),
      );
    } on Object {
      // Not stored this time; the list is still used this run.
    }
  }

  void _take(CameraList list) {
    _version = list.version;
    _cameras = List.unmodifiable(list.cameras);
    _byId = {for (final camera in list.cameras) camera.cameraId: camera};
    final clips = list.clipsBaseUrl?.trim();
    _clipsBaseUrl = clips == null || clips.isEmpty ? null : clips;
  }

  /// Turns the cameras on or off at once and stores the choice. A failed
  /// write leaves it in force for this run only.
  Future<void> setShown(bool shown) async {
    await (_stored ??= _readStored());
    if (shown == _shown) return;
    _shown = shown;
    notifyListeners();
    try {
      await (await _preferences()).setBool(shownKey, shown);
    } on Object {
      // Kept for this run.
    }
  }

  /// The cameras along [lineId] in [direction] if asked for this run.
  RouteCameras? cachedAlongRoute(String lineId, RouteDirection direction) =>
      _routes[(lineId.toLowerCase(), direction)];

  /// Whether the server has answered for the cameras along [lineId] in
  /// [direction] this run, even with none: false after only failures.
  bool answeredAlongRoute(String lineId, RouteDirection direction) =>
      _routes.containsKey((lineId.toLowerCase(), direction));

  /// The cameras beside the route of [lineId] in [direction], in order
  /// along it, or null when the server has no shape for it or they could
  /// not be loaded. Kept for the run, unless the shape's version
  /// [routeVersion] (when the caller knows it) or the list's differs from
  /// theirs. Never throws. Listeners are told when they load, and when they
  /// may be asked for again after they could not be.
  Future<RouteCameras?> alongRoute(
    String lineId,
    RouteDirection direction, {
    String? routeVersion,
  }) {
    final key = (lineId.toLowerCase(), direction);
    final held = _routes[key];
    if (_routes.containsKey(key) && _fits(held, routeVersion)) {
      return Future.value(held);
    }
    final loading = _routeLoading[key];
    if (loading != null) return loading;
    final retryAt = _routeRetryAt[key];
    if (retryAt != null && _clock.now().isBefore(retryAt)) {
      return Future.value(held);
    }
    return _routeLoading[key] = _askRoute(key).whenComplete(() {
      _routeLoading.remove(key);
    });
  }

  bool _fits(RouteCameras? held, String? routeVersion) {
    if (held == null) return true;
    if (routeVersion != null && held.routeVersion != routeVersion) {
      return false;
    }
    final version = _version;
    return version == null || held.cameraVersion == version;
  }

  Future<RouteCameras?> _askRoute((String, RouteDirection) key) async {
    final RouteCameras? found;
    try {
      found = await _api.request(
        () => _client.cameras.alongRoute(key.$1, key.$2),
        group: CallGroup.network,
        tellRider: false,
      );
    } on RateLimitedException {
      _notifyRouteRetry(key);
      return _routes[key];
    } on Object {
      _routeRetryAt[key] = _clock.now().add(retryDelay);
      _notifyRouteRetry(key);
      return _routes[key];
    }
    _routeRetryAt.remove(key);
    _routeRetries.remove(key)?.cancel();
    _routes[key] = found;
    notifyListeners();
    return found;
  }

  /// Tells listeners once [key] may be asked for again.
  void _notifyRouteRetry((String, RouteDirection) key) {
    _routeRetries[key] ??= Timer(retryDelay, () {
      _routeRetries.remove(key);
      _routeRetryAt.remove(key);
      notifyListeners();
    });
  }

  /// The working cameras along [lineId] in [direction] at each pass, in
  /// order along the route, from what has been loaded; empty when nothing
  /// has.
  List<({RouteCamera at, TrafficCamera camera})> along(
    String lineId,
    RouteDirection direction,
  ) {
    final route = cachedAlongRoute(lineId, direction);
    if (route == null) return const [];
    return [
      for (final at in route.cameras)
        if (_byId[at.cameraId] case final camera?) (at: at, camera: camera),
    ];
  }

  /// The working cameras along [lineId] in [direction] from [behind]
  /// behind the point [s] metres along it to [within] ahead, nearest
  /// first, each camera once (at its first pass in that stretch), from
  /// what has been loaded.
  List<CameraAhead> aheadOf(
    String lineId,
    RouteDirection direction,
    double s, {
    double within = aheadWithin,
    double behind = aheadBehind,
  }) {
    final seen = <String>{};
    return [
      for (final (:at, :camera) in along(lineId, direction))
        if (at.s >= s - behind &&
            at.s <= s + within &&
            seen.add(camera.cameraId))
          (at: at, camera: camera, metres: at.s - s),
    ];
  }
}
