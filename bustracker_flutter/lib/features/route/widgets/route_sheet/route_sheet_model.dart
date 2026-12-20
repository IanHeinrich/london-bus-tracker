import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show MonotonicClock, RouteHeadways;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/strip_placement.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/services/favourites_service.dart';
import 'package:bustracker_flutter/services/foreground_poller.dart';
import 'package:bustracker_flutter/services/foreground_retry.dart';
import 'package:bustracker_flutter/services/line_status_service.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/sheet/focus_sheet_model.dart';
import 'package:flutter/widgets.dart';

/// One line in one direction: its stops in calling order with its buses
/// placed among them, a toggle to the other direction, and a star; and,
/// unless the rider has them off, the route's traffic cameras along it.
///
/// The line's buses are asked for at once and every [pollInterval] while
/// the sheet is open and the app is in the foreground. Between polls each
/// fix for the line on the live stream moves its bus at once, the sheet
/// rebuilding at most every [liveRebuildEvery]. The stream alone will not
/// do: it carries only the line's buses near the map's view, and the strip
/// shows the whole line.
///
/// Each bus is placed on the strip where the map draws it now, or else at
/// its fix's `s` carried on at its speed for the fix's age
/// ([placeOnStrip]), so the order, the gaps between the buses and which are
/// bunched agree with the map. They are placed again every second, the sheet
/// rebuilding only when that moves a bus or changes the gaps. The line's
/// disruptions are watched while the sheet is open.
class RouteSheetModel extends FocusSheetModel<RouteFocus>
    with ColumnLineColours<RouteFocus>, StarToggle {
  RouteSheetModel({
    required this.lineId,
    required this.direction,
    NetworkService? network,
    FavouritesService? favourites,
    super.focus,
    LiveService? live,
    TrafficCameraService? cameras,
    ArrivalsService? arrivals,
    LineStatusService? lineStatus,
    BusPositionsProvider? buses,
  }) : _network = network ?? locator<NetworkService>(),
       _cameras = cameras ?? locator<TrafficCameraService>(),
       _favourites = favourites ?? locator<FavouritesService>(),
       _live = live ?? locator<LiveService>(),
       _arrivals = arrivals ?? locator<ArrivalsService>(),
       _lineStatus = lineStatus ?? locator<LineStatusService>(),
       _buses = buses;

  final String lineId;
  final RouteDirection direction;

  final NetworkService _network;
  final FavouritesService _favourites;
  final LiveService _live;
  final TrafficCameraService _cameras;
  final LineStatusService _lineStatus;

  /// Its [ArrivalsService.seconds] ticks once a second, to place the
  /// buses where they are now, and its clock counts a fix's age.
  final ArrivalsService _arrivals;

  Listenable get _seconds => _arrivals.seconds;
  MonotonicClock get _clock => _arrivals.clock;

  /// The buses the map draws, to say where each is drawn now.
  final BusPositionsProvider? _buses;

  LineStatusWatch? _status;

  /// How often the line's buses are asked for.
  static const pollInterval = Duration(seconds: 15);

  /// The least time between two rebuilds for live fixes.
  static const liveRebuildEvery = Duration(seconds: 1);

  /// Fixes from the live stream newer than the last poll's, by plate.
  final _liveFixes = <String, VehicleFix>{};
  StreamSubscription<LiveUpdate>? _liveUpdates;
  Timer? _liveRebuild;
  bool _liveRebuildDue = false;

  final _stops = <RouteDirection, RouteStops?>{};
  bool _stopsLoaded = false;

  /// The line as the server knows it, once loaded: its public name, and
  /// what a favourite keeps.
  BusLine? _line;
  List<LiveVehicle> _vehicles = const [];

  /// The time on the last poll's answer.
  AnswerTime? _polledAt;
  List<LiveVehicle>? _shownVehicles;

  /// The strip as last shown.
  StripPlacement? _strip;

  late final _poller = ForegroundPoller<LiveSnapshot>(
    ask: () => _network.lineVehicles(lineId),
    interval: pollInterval,
    onAnswer: _onPoll,
  );

  @override
  RouteFocus get self => RouteFocus(lineId, direction);

  /// The other way along the line.
  RouteDirection get otherDirection => direction == RouteDirection.outbound
      ? RouteDirection.inbound
      : RouteDirection.outbound;

  /// The public route name, e.g. `N73`.
  String get lineName => _line?.name ?? lineId.toUpperCase();

  /// The line's colour, as the map draws it.
  Color get lineColour => colourOfLine(lineId);

  /// The stops in this direction in calling order, or null until loaded or
  /// when the server has none.
  RouteStops? get stops => _stops[direction];

  /// Whether the stops have loaded (or failed to).
  bool get stopsLoaded => _stopsLoaded;

  /// Whether the server has stops for [otherDirection].
  bool get hasOtherDirection => _stops[otherDirection] != null;

  /// "To X" for [of], X its last stop, or the direction's name until known.
  String directionLabel(RouteDirection of) {
    final terminus = _stops[of]?.terminusName;
    if (terminus != null) return 'To $terminus';
    return of == RouteDirection.outbound ? 'Outbound' : 'Inbound';
  }

  /// The line's buses running in [direction]: the last poll's, each at its
  /// newer live fix if the stream has one, and any the stream has seen
  /// since. The same list until a poll or a live fix changes it.
  List<LiveVehicle> get vehicles => _shownVehicles ??= [
    for (final (:vehicle, answeredAt: _) in _lineFixes())
      if (vehicle.direction == direction) vehicle,
  ];

  /// The line's buses in both directions: the last poll's, each at its
  /// newer live fix if the stream has one, and any the stream has seen
  /// since.
  List<VehicleFix> _lineFixes() {
    final polledAt = _polledAt;
    final polled = {for (final vehicle in _vehicles) vehicle.plate};
    return [
      if (polledAt != null)
        for (final vehicle in _vehicles)
          _liveFixes[vehicle.plate] ?? (vehicle: vehicle, answeredAt: polledAt),
      for (final fix in _liveFixes.values)
        if (!polled.contains(fix.vehicle.plate)) fix,
    ];
  }

  /// [vehicles] as the strip draws them: each at the `s` the map draws it
  /// at now, or else its fix's carried on; those with neither are left
  /// out.
  List<StripBus> get stripBuses => (_strip ??= _placeOnStrip()).buses;

  /// The gaps between [stripBuses] and which of them are bunched, the
  /// line's speed turning metres into minutes.
  RouteHeadways get headways => (_strip ??= _placeOnStrip()).headways;

  /// The disruptions on the line, as last answered; none until then, and
  /// none when the answer fails.
  List<LineDisruption> get disruptions => _status?.disruptions ?? const [];

  StripPlacement _placeOnStrip() => placeOnStrip(
    _lineFixes(),
    direction: direction,
    stopS: stops?.stopS ?? const [],
    drawnAt: (plate) => _buses?.drawnAlong(plate, lineId, direction),
  );

  @override
  bool get isStarred => _favourites.isRouteStarred(lineId);

  /// The route's traffic cameras in order along it, each once at its
  /// first pass (a loop passes some twice); none while the rider has
  /// cameras off.
  List<({RouteCamera at, TrafficCamera camera})> get cameras {
    if (!_cameras.shown) return const [];
    final seen = <String>{};
    return [
      for (final pass in _cameras.along(lineId, direction))
        if (seen.add(pass.camera.cameraId)) pass,
    ];
  }

  /// Opens the camera [cameraId]; back returns to this route.
  void openCamera(String cameraId) =>
      focus.openFrom(self, CameraFocus(cameraId, from: self));

  void onReady() {
    followColumns();
    _favourites.addListener(notifyListeners);
    _cameras.addListener(notifyListeners);
    unawaited(_cameras.load());
    unawaited(_favourites.load().catchError((Object _) {}));
    unawaited(_loadStops());
    unawaited(_loadName());
    _liveUpdates = _live.updates.listen(_onLiveUpdate);
    _seconds.addListener(_onSecond);
    _status = _lineStatus.watch({lineId})..addListener(notifyListeners);
    _poller.start();
  }

  /// How long after the stops fail to load they are asked for again.
  static const stopsRetryDelay = Duration(seconds: 5);

  late final _stopsRetry = ForegroundRetry(
    delay: stopsRetryDelay,
    ask: () => unawaited(_loadStops(isRetry: true)),
  );

  Future<void> _loadStops({bool isRetry = false}) async {
    var failed = false;
    final results = await Future.wait([
      for (final of in RouteDirection.values)
        _network
            .routeStops(lineId, of, tellRider: !isRetry)
            .then<RouteStops?>(
              (stops) => stops,
              onError: (Object _) {
                failed = true;
                return null;
              },
            ),
    ]);
    if (disposed) return;
    for (final (i, of) in RouteDirection.values.indexed) {
      _stops[of] = results[i] ?? _stops[of];
    }
    if (failed) _stopsRetry.schedule();
    _stopsLoaded = true;
    _strip = null;
    notifyListeners();
    unawaited(_loadCameras(_stops[direction]?.version));
  }

  Future<void> _loadCameras(String? routeVersion) async {
    await _cameras.alongRoute(lineId, direction, routeVersion: routeVersion);
    if (!disposed) notifyListeners();
  }

  Future<void> _loadName() async {
    final BusLine? line;
    try {
      line = await _findLine();
    } on Object {
      return;
    }
    if (disposed || line == null) return;
    _line = line;
    notifyListeners();
  }

  Future<BusLine?> _findLine() async {
    final id = lineId.toLowerCase();
    for (final line in await _network.lines()) {
      if (line.lineId.toLowerCase() == id) return line;
    }
    return null;
  }

  void _onPoll(LiveSnapshot snapshot) {
    _vehicles = snapshot.vehicles;
    _polledAt = AnswerTime(snapshot.serverTime, _clock);
    _shownVehicles = null;
    _strip = null;
    // The poll says which buses run; a live fix outlives it only while
    // newer.
    final polled = {
      for (final vehicle in snapshot.vehicles) vehicle.plate: vehicle,
    };
    _liveFixes.removeWhere((plate, live) {
      final fresh = polled[plate];
      return fresh == null ||
          !live.vehicle.recordedAt.isAfter(fresh.recordedAt);
    });
    notifyListeners();
  }

  /// Takes the line's fixes from a live message. The stream drops buses
  /// that leave the map's view, so only the poll removes them.
  void _onLiveUpdate(LiveUpdate update) {
    final line = lineId.toLowerCase();
    var changed = false;
    for (final vehicle in update.vehicles) {
      if (vehicle.lineId.toLowerCase() != line) continue;
      final held = _liveFixes[vehicle.plate]?.vehicle ?? _polled(vehicle.plate);
      if (held != null && !vehicle.recordedAt.isAfter(held.recordedAt)) {
        continue;
      }
      _liveFixes[vehicle.plate] = (
        vehicle: vehicle,
        answeredAt: AnswerTime(update.serverTime, _clock),
      );
      _shownVehicles = null;
      _strip = null;
      changed = true;
    }
    if (changed) _rebuildForLive();
  }

  LiveVehicle? _polled(String plate) {
    for (final vehicle in _vehicles) {
      if (vehicle.plate == plate) return vehicle;
    }
    return null;
  }

  /// Rebuilds now, or once [liveRebuildEvery] after the last such rebuild.
  void _rebuildForLive() {
    if (_liveRebuild != null) {
      _liveRebuildDue = true;
      return;
    }
    notifyListeners();
    _liveRebuild = Timer(liveRebuildEvery, () {
      _liveRebuild = null;
      if (!_liveRebuildDue || disposed) return;
      _liveRebuildDue = false;
      notifyListeners();
    });
  }

  /// Places the buses again where they are now, and rebuilds when that
  /// moves one by a metre or more or changes the gaps.
  void _onSecond() {
    final shown = _strip;
    // Not shown yet: the next build places them.
    if (shown == null || shown.buses.isEmpty) return;
    final now = _placeOnStrip();
    if (samePlacement(shown, now)) return;
    _strip = now;
    notifyListeners();
  }

  /// Switches to [to], in place of this direction.
  void showDirection(RouteDirection to) {
    if (to == direction) return;
    focus.replaceFrom(self, RouteFocus(lineId, to));
  }

  /// Opens the stop [naptanId], as tapping its dot on the map does; back
  /// returns to this route.
  void openStop(String naptanId) => focus.openFrom(self, StopFocus(naptanId));

  /// Stars the line in this direction. Throws [StateError] for a line the
  /// server does not know.
  @override
  Future<void> star() async {
    final line = _line ?? await _findLine();
    if (line == null) throw StateError('Unknown line $lineId');
    await _favourites.addRoute(line, direction: direction);
  }

  @override
  Future<void> unstar() => _favourites.removeRoute(lineId);

  @override
  void dispose() {
    _stopsRetry.cancel();
    unawaited(_liveUpdates?.cancel());
    _liveRebuild?.cancel();
    _poller.close();
    _seconds.removeListener(_onSecond);
    _status?.removeListener(notifyListeners);
    _status?.close();
    _favourites.removeListener(notifyListeners);
    _cameras.removeListener(notifyListeners);
    super.dispose();
  }
}
