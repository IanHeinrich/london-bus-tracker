import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    as core
    show RouteDirection;
import 'package:bustracker_core/bustracker_core.dart'
    show
        ClockSkew,
        DisplayState,
        DisplayTrack,
        DisplayTuning,
        MonotonicClock,
        SimplifiedRoute,
        TrackUpdate;
import 'package:bustracker_flutter/app/app.locator.dart';
import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:bustracker_flutter/services/live_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_sprites.dart'
    show BadgeSlot;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_style.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// The live buses, animated between updates: one core [DisplayTrack] per
/// plate, fed from [LiveService] with its route shape from
/// [RouteShapeService], and evaluated each frame at the server's time as
/// [ClockSkew] estimates it from a [MonotonicClock].
///
/// A bus whose route shape has not loaded is drawn at its reported fix; the
/// shape is asked for in the background the first time a bus needs it,
/// paced by [RouteShapeService]'s background allowance (a bus past it asks
/// again with its next update), and the buses on it move onto it when it
/// arrives.
///
/// The line's stops in that direction are asked for once its shape is in.
/// Once both are in, the drawn bus pauses at each stop it reaches
/// ([DisplayTuning.stopDwell]); until then it runs on without pausing, and
/// the buses on the line take the stops up when they arrive.
///
/// Stale buses (by the server's flag, or held past the extrapolation
/// horizon) are drawn faded with a no-location tag, and so is every bus while
/// the stream is not live: those positions are as of the last message, not
/// now.
///
/// The device clock comes from [clock], made afresh, with the skew
/// forgotten, each time the app returns to the foreground, as a stopwatch
/// need not count time asleep.
///
/// How each bus looks, and whether it is drawn at all, is up to [styler],
/// which the map sets for its focus: by default a live or stale marker,
/// amber when stuck, indigo for a night route, with the ends-early tag from
/// the server's flag ([defaultStyle]).
class LiveBusPositions extends ChangeNotifier implements BusPositionsProvider {
  LiveBusPositions({
    LiveService? live,
    RouteShapeService? shapes,
    MonotonicClock Function()? clock,
    this.tuning = const DisplayTuning(),
  }) : _live = live ?? locator<LiveService>(),
       _shapes = shapes ?? locator<RouteShapeService>(),
       _newClock = clock ?? MonotonicClock.new {
    _clock = _newClock();
    _skew = ClockSkew(tuning: tuning);
    _updates = _live.updates.listen(_onUpdate);
    _live.addListener(_onConnectionChanged);
    _connection = _live.connection;
    _lifecycle = ForegroundWatcher(onShow: _onShow);
  }

  /// The blend, fade and clock thresholds every track works to.
  final DisplayTuning tuning;

  BusStyler _styler = defaultStyle;

  /// How each bus is drawn. Setting it redraws every bus; null restores
  /// [defaultStyle].
  BusStyler get styler => _styler;
  set styler(BusStyler? value) {
    final styler = value ?? defaultStyle;
    if (identical(styler, _styler)) return;
    _styler = styler;
    notifyListeners();
  }

  /// A live marker, amber when the server flags the bus as stuck, indigo
  /// on a night route (N73 …), faded when [stale] (which wins over stuck:
  /// a bus with no fresh position is not known to be stuck), tagged when
  /// the server flags the bus as ending early.
  static BusStyle defaultStyle(LiveVehicle vehicle, {required bool stale}) =>
      BusStyle.of(
        stale
            ? BusVariant.stale
            : vehicle.flags.contains(LiveVehicleFlag.stuck)
            ? BusVariant.stuck
            : (isNightRoute(vehicle.lineId)
                  ? BusVariant.night
                  : BusVariant.live),
        endsEarly: vehicle.flags.contains(LiveVehicleFlag.endsEarly),
      );

  /// Whether [lineId] is a night route: its name starts with N.
  static bool isNightRoute(String lineId) =>
      lineId.startsWith('n') || lineId.startsWith('N');

  final LiveService _live;
  final RouteShapeService _shapes;
  final MonotonicClock Function() _newClock;
  late MonotonicClock _clock;
  late final ClockSkew _skew;
  late final StreamSubscription<LiveUpdate> _updates;
  late final ForegroundWatcher _lifecycle;
  late LiveConnection _connection;

  final _buses = <String, _Bus>{};
  bool _animating = false;

  /// The markers last drawn, and what is drawn instead of evaluating the
  /// tracks between coming back to the foreground and the first message:
  /// they are held faded where they were.
  List<BusMarker> _last = const [];
  List<BusMarker> _held = const [];

  @override
  bool get isAnimating => _animating;

  /// The frame [_frameNow] was read for.
  Duration? _frameTime;
  DateTime? _frameNow;

  /// The device clock for the frame at [frameTime]: read once a frame, so
  /// [markersAt] and [markerOf] put a bus in the same place for it. Read
  /// afresh after any change to the buses, which comes between frames.
  DateTime _nowAt(Duration frameTime) {
    final now = _frameNow;
    if (now != null && frameTime == _frameTime) return now;
    _frameTime = frameTime;
    return _frameNow = _clock.now();
  }

  @override
  List<BusMarker> markersAt(Duration frameTime) {
    if (_buses.isEmpty) {
      _animating = false;
      return _last = const [];
    }
    // Without an estimate the device clock stands in for the server's, and
    // a track never runs back from a time it has drawn, so a fast device
    // clock would carry every bus to its horizon. Hold them instead.
    if (!_skew.hasEstimate) {
      _animating = false;
      return _held;
    }
    final serverNow = _skew.toServerTime(_nowAt(frameTime));
    final live = _connection == LiveConnection.live;
    var animating = false;
    final markers = <BusMarker>[];
    for (final bus in _buses.values) {
      final state = bus.track.stateAt(serverNow);
      final marker = bus.marker(state, live: live, styler: _styler);
      if (marker == null) continue;
      if (state.isAnimating) animating = true;
      markers.add(marker);
    }
    _animating = animating;
    return _last = markers;
  }

  @override
  BusMarker? markerOf(String id, Duration frameTime) {
    final bus = _buses[id];
    if (bus == null) return null;
    if (!_skew.hasEstimate) {
      for (final marker in _held) {
        if (marker.id == id) return marker;
      }
      return null;
    }
    return bus.marker(
      bus.track.stateAt(_skew.toServerTime(_nowAt(frameTime))),
      live: _connection == LiveConnection.live,
      styler: _styler,
    );
  }

  /// Where [markerOf] would place the bus [plate] now, along the line and
  /// direction of its latest update; null when it is not on its route shape,
  /// is fading, or there is no such bus or no estimate of the server's
  /// clock.
  @override
  AlongRoute? alongRouteNow(String plate) {
    final bus = _buses[plate];
    if (bus == null || !_skew.hasEstimate) return null;
    final route = bus.route;
    final direction = bus.vehicle.direction;
    if (route == null || direction == null) return null;
    final state = bus.track.stateAt(_skew.toServerTime(_clock.now()));
    final s = state.s;
    // A fade may still draw the bus on the line it is leaving.
    if (s == null || state.opacity < 1) return null;
    return (
      lineId: bus.vehicle.lineId,
      direction: direction,
      s: route.toSourceS(s),
    );
  }

  void _onUpdate(LiveUpdate update) {
    _frameNow = null;
    _skew.observe(update.serverTime, _clock.now());
    if (update.isSnapshot) {
      final current = _live.vehicles;
      _buses.removeWhere((plate, _) => !current.containsKey(plate));
    }
    for (final plate in update.removed) {
      _buses.remove(plate);
    }
    for (final vehicle in update.vehicles) {
      final bus = _buses[vehicle.plate] ??= _Bus(DisplayTrack(tuning: tuning));
      _feed(bus, vehicle);
    }
    _animating = _buses.isNotEmpty;
    notifyListeners();
  }

  /// Gives [bus] the update [vehicle], on its route shape if loaded, and
  /// asks for the shape the first time one is missing.
  void _feed(_Bus bus, LiveVehicle vehicle) {
    if (bus.label == null || bus.vehicle.lineId != vehicle.lineId) {
      bus.label = vehicle.lineId.toUpperCase();
    }
    bus.vehicle = vehicle;
    final direction = vehicle.direction;
    SimplifiedRoute? route;
    List<double>? stops;
    if (direction != null && vehicle.s != null) {
      final lineId = vehicle.lineId;
      route = _shapes.cached(lineId, direction);
      if (route == null && !_shapes.isKnown(lineId, direction)) {
        unawaited(
          _shapes
              .shape(lineId, direction, background: true)
              .then<void>(
                (route) => _onShape(lineId, direction, route),
                onError: (Object _) {},
              ),
        );
      }
      if (route != null) {
        // Asked for only once the line has a shape to pause along.
        final lineStops = _shapes.cachedStops(lineId, direction);
        if (lineStops == null && !_shapes.areStopsKnown(lineId, direction)) {
          unawaited(
            _shapes
                .stops(lineId, direction, background: true)
                .then<void>(
                  (stops) => _onStops(lineId, direction, stops),
                  onError: (Object _) {},
                ),
          );
        }
        // The same list each time, so an unchanged update is recognised.
        stops = lineStops?.arcLengths;
      }
    }
    bus.route = route;
    bus.track.update(
      TrackUpdate(
        lineId: vehicle.lineId,
        direction: direction == null ? null : _coreDirection(direction),
        recordedAt: vehicle.recordedAt,
        lat: vehicle.lat,
        lon: vehicle.lon,
        s: vehicle.s,
        v: vehicle.v,
        heading: vehicle.heading,
      ),
      route: route,
      stops: stops,
    );
  }

  /// Moves the buses on [lineId] in [direction] onto its newly loaded
  /// [route].
  void _onShape(
    String lineId,
    RouteDirection direction,
    SimplifiedRoute? route,
  ) {
    if (route == null) return;
    _refeed(lineId, direction);
  }

  /// Has the buses on [lineId] in [direction] pause at its newly loaded
  /// [stops], once they are on its shape.
  void _onStops(String lineId, RouteDirection direction, LineStops? stops) {
    if (stops == null || _shapes.cached(lineId, direction) == null) return;
    _refeed(lineId, direction);
  }

  /// Feeds the buses on [lineId] in [direction] their latest update again.
  void _refeed(String lineId, RouteDirection direction) {
    var changed = false;
    for (final bus in _buses.values) {
      final vehicle = bus.vehicle;
      if (vehicle.lineId == lineId && vehicle.direction == direction) {
        _feed(bus, vehicle);
        changed = true;
      }
    }
    if (!changed) return;
    _frameNow = null;
    _animating = true;
    notifyListeners();
  }

  /// Redraws when the connection changes, and drops every bus when the
  /// service stops watching.
  void _onConnectionChanged() {
    final connection = _live.connection;
    final stopped =
        connection == LiveConnection.idle &&
        _live.vehicles.isEmpty &&
        _buses.isNotEmpty;
    if (connection == _connection && !stopped) return;
    _frameNow = null;
    _connection = connection;
    if (stopped) {
      _buses.clear();
      _animating = false;
    }
    notifyListeners();
  }

  void _onShow() {
    _clock = _newClock();
    _frameNow = null;
    _skew.reset();
    _held = [
      for (final marker in _last)
        BusMarker(
          id: marker.id,
          label: marker.label,
          position: marker.position,
          heading: marker.heading,
          variant: BusVariant.stale,
          endsEarly: marker.endsEarly,
          opacity: marker.opacity,
          fill: marker.fill,
          slot: marker.slot,
        ),
    ];
    notifyListeners();
  }

  static core.RouteDirection _coreDirection(RouteDirection direction) =>
      switch (direction) {
        RouteDirection.outbound => core.RouteDirection.outbound,
        RouteDirection.inbound => core.RouteDirection.inbound,
      };

  @override
  void dispose() {
    unawaited(_updates.cancel());
    _live.removeListener(_onConnectionChanged);
    _lifecycle.dispose();
    super.dispose();
  }
}

/// One plate's track and its latest update.
class _Bus {
  _Bus(this.track);

  final DisplayTrack track;
  late LiveVehicle vehicle;

  /// The route shape [vehicle] was given to [track] on, if any.
  SimplifiedRoute? route;

  /// Where the painter keeps this bus's badge between frames.
  final slot = BadgeSlot();

  /// The line id as the badge shows it, e.g. N73.
  String? label;

  /// How to draw this bus in [state] as [styler] says, or null when it
  /// says not to; stale unless [live].
  BusMarker? marker(
    DisplayState state, {
    required bool live,
    required BusStyler styler,
  }) {
    final stale =
        !live ||
        state.pastHorizon ||
        vehicle.flags.contains(LiveVehicleFlag.stale);
    final style = styler(vehicle, stale: stale);
    if (style == null) return null;
    return BusMarker(
      id: vehicle.plate,
      label: label!,
      position: LatLng(state.position.lat, state.position.lon),
      heading: state.headingDegrees,
      variant: style.variant,
      endsEarly: style.endsEarly,
      opacity: state.opacity,
      fill: style.fill,
      slot: slot,
      catchingUp: state.catchingUp,
      recalibration: state.recalibration,
    );
  }
}
