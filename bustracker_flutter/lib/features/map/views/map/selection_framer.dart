import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart' show RouteDirection;
import 'package:bustracker_flutter/features/map/views/map/bus_follower.dart';
import 'package:bustracker_flutter/features/map/views/map/map_camera_driver.dart';
import 'package:bustracker_flutter/features/map/views/map/map_focus_drawing.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/services/route_shape_service.dart';
import 'package:bustracker_flutter/services/traffic_camera_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show EdgeInsets, Rect;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Frames the selection, the focused stop, bus, route or traffic camera, in
/// the clear part of the map: as it is focused, when the rider asks for it
/// back, and as that part changes size. Tells whether it has left it.
class SelectionFramer {
  SelectionFramer({
    required MapCameraDriver camera,
    required BusFollower follower,
    required MapFocusService focus,
    required MapFocusDrawing drawing,
    required TrafficCameraService cameras,
    required RouteShapeService shapes,
    required VoidCallback onFramed,
  }) : _camera = camera,
       _follower = follower,
       _focus = focus,
       _drawing = drawing,
       _cameras = cameras,
       _shapes = shapes,
       _onFramed = onFramed;

  /// The zoom a stop is brought back at, at least.
  static const stopZoom = 16.0;

  /// The zoom a traffic camera is shown at: a street or two across, its
  /// cone plain on the road.
  static const cameraZoom = 17.0;

  /// The space kept around a route the camera is fitted to, in logical
  /// pixels.
  static const routeMargin = 40.0;

  /// How much of a fitted route must be in the clear part of the map for it
  /// to count as in view.
  static const routeInView = 0.6;

  final MapCameraDriver _camera;
  final BusFollower _follower;
  final MapFocusService _focus;
  final MapFocusDrawing _drawing;
  final TrafficCameraService _cameras;
  final RouteShapeService _shapes;

  /// Called when [outOfView] may answer differently.
  final VoidCallback _onFramed;

  /// Whether the camera glides in to the focused stop at [stopZoom] once it
  /// has loaded: from a route's fit, every line at the stop would show.
  bool _glideToStop = false;

  LatLngBounds? _routeBounds;
  Timer? _routeRetry;
  bool _disposed = false;

  /// Takes the change of focus from [previous]. A stop opened from a route
  /// is glided in to: from the route itself, or, in [twoColumns], in place
  /// of another stop beside the route.
  void focusChanged(MapFocus previous, {required bool twoColumns}) {
    final stack = _focus.stack;
    final besideRoute =
        twoColumns &&
        previous is StopFocus &&
        stack.length >= 2 &&
        stack[stack.length - 2] is RouteFocus;
    _glideToStop =
        _focus.current is StopFocus && (previous is RouteFocus || besideRoute);
    _routeRetry?.cancel();
    _routeRetry = null;
    if (_focus.current is! RouteFocus) _routeBounds = null;
  }

  /// Brings the new focus into view. A stop waits for [stopLoaded].
  void bringIntoView() {
    switch (_focus.current) {
      case BusFocus():
        _follower.sync();
      case final RouteFocus route:
        if (_camera.camera != null) unawaited(_showRoute(route));
      case final CameraFocus focus:
        unawaited(_showTrafficCamera(focus));
      case StopFocus() || NearbyFocus():
        break;
    }
  }

  /// Brings the focused stop into view, now that it has loaded.
  void stopLoaded() {
    final camera = _camera.camera;
    final at = _drawing.focusedPoint;
    if (camera == null || at == null) return;
    if (_glideToStop) {
      _camera.glideToClearCentre(at, math.max(camera.zoom, stopZoom));
    } else {
      _camera.keepInView(at);
    }
  }

  /// Puts a focused stop, traffic camera or route back in the middle of the
  /// clear part of the map at the zoom it is at; a followed bus goes there
  /// by itself.
  void keepCentred() {
    final camera = _camera.camera;
    if (camera == null || _disposed) return;
    switch (_focus.current) {
      case StopFocus() || CameraFocus():
        _glideToPoint(camera.zoom);
      case final RouteFocus route when _routeRetry == null:
        unawaited(_showRoute(route, glide: true));
      case RouteFocus() || BusFocus() || NearbyFocus():
        break;
    }
  }

  /// Brings the selection back into view: centres a stop at [stopZoom] or
  /// closer or a traffic camera at [cameraZoom], centres a bus and follows
  /// it again, or fits the route again.
  void recentre() {
    final camera = _camera.camera;
    if (camera == null || _disposed) return;
    switch (_focus.current) {
      case StopFocus():
        _glideToPoint(math.max(camera.zoom, stopZoom));
      case CameraFocus():
        _glideToPoint(cameraZoom);
      case BusFocus():
        _follower.resume();
        _onFramed();
      case final RouteFocus route:
        unawaited(_showRoute(route, glide: true));
      case NearbyFocus():
        break;
    }
  }

  void _glideToPoint(double zoom) {
    final at = _drawing.focusedPoint;
    if (at != null) _camera.glideToClearCentre(at, zoom);
  }

  /// Centres the camera of [focus] at [cameraZoom], once the list has it.
  Future<void> _showTrafficCamera(CameraFocus focus) async {
    if (_cameras.byId(focus.cameraId) == null) await _cameras.load();
    if (_disposed || _camera.camera == null || _focus.current != focus) return;
    final at = _drawing.focusedPoint;
    if (at == null) return;
    _camera.glideToClearCentre(at, cameraZoom);
    _onFramed();
  }

  /// Fits the map to [focus]'s route, gliding there if [glide]. A shape
  /// that fails to load is tried again, and then the map is left alone if it
  /// has moved since [askedFrom], where it was at the first try.
  Future<void> _showRoute(
    RouteFocus focus, {
    bool glide = false,
    MapCamera? askedFrom,
  }) async {
    _routeRetry?.cancel();
    _routeRetry = null;
    final from = askedFrom ?? _camera.mapController.camera;
    final RouteFocus(:String lineId, :RouteDirection direction) = focus;
    final route = await _shapes.shape(lineId, direction);
    if (_disposed || _focus.current != focus) return;
    if (route == null) {
      final wait = _shapes.shapeRetryIn(lineId, direction);
      if (wait == null) return;
      _routeRetry?.cancel();
      _routeRetry = Timer(
        wait,
        () => unawaited(_showRoute(focus, glide: glide, askedFrom: from)),
      );
      return;
    }
    final points = [
      for (final point in route.line.points) LatLng(point.lat, point.lon),
    ];
    if (points.isEmpty) return;
    _routeBounds = LatLngBounds.fromPoints(points);
    final camera = _camera.mapController.camera;
    if (askedFrom != null &&
        (camera.center != askedFrom.center || camera.zoom != askedFrom.zoom)) {
      _onFramed();
      return;
    }
    final covered = _camera.covered(
      _camera.mapController.camera.nonRotatedSize,
    );
    _camera.fit(
      CameraFit.coordinates(
        coordinates: points,
        padding: EdgeInsets.fromLTRB(
          covered.left + routeMargin,
          routeMargin,
          routeMargin,
          covered.bottom + routeMargin,
        ),
      ),
      glide: glide,
    );
    _onFramed();
  }

  /// Whether the selection is out of [clear], the clear part of the map
  /// under [camera], or the rider panned off a followed bus.
  bool outOfView(MapCamera camera, Rect clear) {
    switch (_focus.current) {
      case NearbyFocus():
        return false;
      case StopFocus() || CameraFocus():
        final at = _drawing.focusedPoint;
        return at != null && !clear.contains(camera.latLngToScreenOffset(at));
      case BusFocus():
        final at = _follower.followedAt;
        return _follower.paused ||
            (at != null && !clear.contains(camera.latLngToScreenOffset(at)));
      case RouteFocus():
        final bounds = _routeBounds;
        return bounds != null && _routeOutOfView(bounds, camera, clear);
    }
  }

  static bool _routeOutOfView(
    LatLngBounds bounds,
    MapCamera camera,
    Rect clear,
  ) {
    final route = Rect.fromPoints(
      camera.latLngToScreenOffset(bounds.northWest),
      camera.latLngToScreenOffset(bounds.southEast),
    );
    final area = route.width * route.height;
    if (area <= 0) return !clear.contains(route.center);
    final shown = route.intersect(clear);
    final inside = shown.width <= 0 || shown.height <= 0
        ? 0.0
        : shown.width * shown.height;
    return inside / area < routeInView;
  }

  void dispose() {
    _disposed = true;
    _routeRetry?.cancel();
  }
}
