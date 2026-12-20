import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/foreground_retry.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/network_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/foundation.dart';

/// Loads and holds what the map needs to draw the focus: a stop's detail, a
/// bus's line, and the stops and traffic cameras along a route or a bus's
/// line. What fails to load is tried again while it is still wanted.
class FocusLoader {
  FocusLoader({
    required MapFocusService focus,
    required LiveService live,
    required NetworkService network,
    required TrafficCameraService cameras,
    required void Function({required bool first}) onStop,
    required VoidCallback onRouteStops,
  }) : _focus = focus,
       _live = live,
       _network = network,
       _cameras = cameras,
       _onStop = onStop,
       _onRouteStops = onRouteStops;

  /// How long after a failed load it is tried again. Cameras wait as
  /// [TrafficCameraService] says instead.
  static const retryDelay = Duration(seconds: 5);

  final MapFocusService _focus;
  final LiveService _live;
  final NetworkService _network;
  final TrafficCameraService _cameras;

  /// Called when the focused stop has loaded, `first` unless it had before.
  final void Function({required bool first}) _onStop;

  /// Called when [routeStops] have loaded.
  final VoidCallback _onRouteStops;

  late final _stopRetry = ForegroundRetry(
    delay: retryDelay,
    ask: () => _loadFocusedStop(isRetry: true),
  );
  late final _routeStopsRetry = ForegroundRetry(
    delay: retryDelay,
    ask: () => _loadRouteStops(isRetry: true),
  );
  bool _disposed = false;

  /// The focused stop's detail, once loaded.
  StopDetail? get stopDetail =>
      _isFocused(_stopDetail?.stop.naptanId) ? _stopDetail : null;
  StopDetail? _stopDetail;

  /// The focused bus's line, in lower case, and its direction, once seen on
  /// the stream.
  String? get busLineId => _busLineId;
  String? _busLineId;
  RouteDirection? get busDirection => _busDirection;
  RouteDirection? _busDirection;

  /// The focused route's, or the focused bus's line's, stops, and where
  /// along the line each is.
  List<BusStop> get routeStops => _routeStops;
  List<BusStop> _routeStops = const [];
  List<double?> get routeStopS => _routeStopS;
  List<double?> _routeStopS = const [];

  /// The line, in lower case, and direction [routeStops] are of, set as they
  /// are asked for.
  (String, RouteDirection)? get routeStopsOf => _routeStopsOf;
  (String, RouteDirection)? _routeStopsOf;

  bool _isFocused(String? naptanId) =>
      naptanId != null && _focus.current == StopFocus(naptanId);

  void start() => _cameras.addListener(_askRouteCameras);

  /// Lets go of the last focus's data and loads the new one's line. Its
  /// stop waits for [loadStop].
  void focusChanged() {
    _stopRetry.cancel();
    _stopDetail = null;
    _busLineId = null;
    _busDirection = null;
    if (!takeBusLine()) _loadLine();
  }

  /// Takes the focused bus's line and direction from the stream, loading
  /// along the line if they changed. Returns whether they did. A bus that has
  /// left the stream keeps its last.
  bool takeBusLine() {
    final focus = _focus.current;
    final vehicle = focus is BusFocus ? _live.vehicles[focus.plate] : null;
    if (vehicle == null) return false;
    final lineId = vehicle.lineId.toLowerCase();
    if (lineId == _busLineId && vehicle.direction == _busDirection) {
      return false;
    }
    _busLineId = lineId;
    _busDirection = vehicle.direction;
    _loadLine();
    return true;
  }

  /// The focused route, or the focused bus's line in its direction once seen
  /// on the stream.
  (String, RouteDirection)? get _line {
    final busLine = _busLineId;
    final busDirection = _busDirection;
    return switch (_focus.current) {
      RouteFocus(:final lineId, :final direction) => (
        lineId.toLowerCase(),
        direction,
      ),
      BusFocus() when busLine != null && busDirection != null => (
        busLine,
        busDirection,
      ),
      _ => null,
    };
  }

  void _loadLine() {
    _syncRouteStops();
    _askRouteCameras();
  }

  void _askRouteCameras() {
    final line = _line;
    if (line == null || _cameras.answeredAlongRoute(line.$1, line.$2)) return;
    unawaited(_cameras.alongRoute(line.$1, line.$2));
  }

  void _syncRouteStops() {
    final line = _line;
    if (line == _routeStopsOf) return;
    _routeStopsRetry.cancel();
    _routeStopsOf = line;
    _routeStops = const [];
    _routeStopS = const [];
    unawaited(_loadRouteStops());
  }

  Future<void> _loadRouteStops({bool isRetry = false}) async {
    final of = _routeStopsOf;
    if (of == null) return;
    final RouteStops? stops;
    try {
      stops = await _network.routeStops(of.$1, of.$2, tellRider: !isRetry);
    } on Object catch (error) {
      debugPrint('Map: the stops of ${of.$1} failed to load: $error');
      if (_disposed || of != _routeStopsOf) return;
      _routeStopsRetry.schedule();
      return;
    }
    if (_disposed || of != _routeStopsOf || stops == null) return;
    _routeStops = stops.stops;
    _routeStopS = stops.stopS;
    _onRouteStops();
  }

  /// Loads the focused stop again, unless it has loaded or a retry is due.
  void ensureStop() {
    if (stopDetail == null && !_stopRetry.isPending) loadStop();
  }

  /// Loads the focused stop, if one is.
  void loadStop() => _loadFocusedStop();

  void _loadFocusedStop({bool isRetry = false}) {
    final focus = _focus.current;
    if (focus is StopFocus) {
      unawaited(_loadStop(focus.naptanId, tellRider: !isRetry));
    }
  }

  Future<void> _loadStop(String naptanId, {required bool tellRider}) async {
    final StopDetail? detail;
    try {
      detail = await _network.stop(naptanId, tellRider: tellRider);
    } on Object catch (error) {
      debugPrint('Map: the focused stop failed to load: $error');
      if (_disposed || !_isFocused(naptanId)) return;
      _stopRetry.schedule();
      return;
    }
    if (detail == null || _disposed || !_isFocused(naptanId)) return;
    final first = stopDetail == null;
    _stopDetail = detail;
    _onStop(first: first);
  }

  void dispose() {
    _disposed = true;
    _cameras.removeListener(_askRouteCameras);
    _stopRetry.cancel();
    _routeStopsRetry.cancel();
  }
}
