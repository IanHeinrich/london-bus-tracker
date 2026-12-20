import 'dart:async';
import 'dart:math' as math;

import 'package:bustracker_flutter/features/map/views/map/map_camera_driver.dart';
import 'package:bustracker_flutter/features/map/widgets/app_map/app_map.dart'
    show CameraMove;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Keeps the focused bus in the middle of the clear part of the map as it
/// moves, frame by frame where the bus layer draws it. A pan by the rider
/// pauses it until [resume]; a zoom holds it off until the zoom is done,
/// then it glides to centre the bus at the new zoom.
class BusFollower {
  BusFollower({
    required MapCameraDriver camera,
    required BusPositionsProvider buses,
    required String? Function() plate,
  }) : _camera = camera,
       _buses = buses,
       _plate = plate;

  /// How long the camera takes to catch up with a followed bus that jumped.
  static const followGlide = Duration(milliseconds: 450);

  /// How far from the middle of the clear part a followed bus must be, in
  /// logical pixels, for the camera to glide to it rather than move with
  /// it: much further than a bus moves in a frame, even sliding.
  static const followJump = 48.0;

  /// How long after the last zoom by the rider following waits to take the
  /// camera back, for zooms flutter_map reports no end of (the scroll
  /// wheel, a double-tap drag) and between a pinch's steps.
  static const zoomSettle = Duration(milliseconds: 200);

  final MapCameraDriver _camera;
  final BusPositionsProvider _buses;

  /// The bus to follow: the focused one, or null.
  final String? Function() _plate;

  int? _followFrame;

  /// The camera's centre and the frame time a catch-up with a followed bus
  /// began at, while one runs.
  ({LatLng from, Duration start})? _catchUp;

  /// Where the followed bus was last drawn, or null when it was not.
  LatLng? get followedAt => _followedAt;
  LatLng? _followedAt;

  /// Whether the rider panned off the bus, until [resume].
  bool get paused => _paused;
  bool _paused = false;

  /// Whether a pinch or a double-tap zoom is under way, from the map's
  /// start and end events: following waits for it, as flutter_map keeps
  /// the pinch's start point under the fingers and would undo each move.
  bool _zoomGesture = false;

  Timer? _zoomSettle;

  /// Whether the next step of following glides to the bus however near:
  /// after a zoom, to centre it at the new zoom.
  bool _glideOnResume = false;

  StreamSubscription<MapEvent>? _mapEvents;
  bool _disposed = false;

  /// Starts watching the map for pinches and double-tap zooms.
  void start() {
    _mapEvents = _camera.mapController.mapEventStream.listen(_onMapEvent);
  }

  /// Whether the camera follows the focused bus: not after a pan until
  /// [resume].
  bool get _following =>
      !_disposed &&
      _plate() != null &&
      !_paused &&
      !_zooming &&
      _camera.camera != null;

  /// Whether the rider is zooming, by a gesture or within [zoomSettle] of
  /// their last zoom.
  bool get _zooming => _zoomGesture || (_zoomSettle?.isActive ?? false);

  /// A move of the camera: a pan by the rider pauses following a bus, and
  /// a zoom holds it off until the zoom is done.
  void cameraMoved(CameraMove move) {
    if (move == CameraMove.pan && _plate() != null) pause();
    if (move == CameraMove.zoom) holdForZoom(zoomSettle);
  }

  /// Stops following for [hold], to follow again after it, gliding to the
  /// bus at the new zoom.
  void holdForZoom(Duration hold) {
    stop();
    _zoomSettle?.cancel();
    _zoomSettle = Timer(hold, _resumeAfterZoom);
  }

  /// Stops following until [resume].
  void pause() {
    _paused = true;
    stop();
  }

  /// Follows again after [pause].
  void resume() {
    _paused = false;
    sync();
  }

  /// Forgets the bus followed before a change of focus.
  void reset() {
    stop();
    _followedAt = null;
    _glideOnResume = false;
    _paused = false;
  }

  /// Tracks a pinch or double-tap zoom from the map's start and end events.
  void _onMapEvent(MapEvent event) {
    switch (event) {
      case MapEventMoveStart(source: MapEventSource.multiFingerGestureStart) ||
          MapEventDoubleTapZoomStart():
        _zoomGesture = true;
        stop();
      case MapEventMoveEnd(source: MapEventSource.multiFingerEnd) ||
          MapEventDoubleTapZoomEnd():
        if (!_zoomGesture) return;
        _zoomGesture = false;
        _resumeAfterZoom();
      default:
        break;
    }
  }

  /// Once the rider has stopped zooming, follows again, gliding to centre
  /// the bus at the new zoom.
  void _resumeAfterZoom() {
    if (_zooming || _disposed) return;
    _glideOnResume = true;
    sync();
  }

  /// Starts moving the camera with the followed bus from the next frame,
  /// unless it already is or nothing is followed.
  void sync() {
    if (_followFrame != null || !_following) return;
    _followFrame = SchedulerBinding.instance.scheduleFrameCallback(_step);
  }

  void stop() {
    _catchUp = null;
    final frame = _followFrame;
    if (frame == null) return;
    SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    _followFrame = null;
  }

  /// One frame of following: puts the bus, where the bus layer draws it
  /// this frame, in the middle of the clear part of the map, gliding there
  /// over [followGlide] when it is further than [followJump] away. Holds
  /// while the bus is not drawn. Runs again next frame while the bus moves
  /// or the glide runs, and from the next change of the buses otherwise.
  void _step(Duration now) {
    _followFrame = null;
    final plate = _plate();
    if (!_following || plate == null) {
      _catchUp = null;
      return;
    }
    final marker = _buses.markerOf(plate, now);
    final at = marker == null || marker.opacity <= 0 ? null : marker.position;
    _followedAt = at;
    if (at == null) {
      _catchUp = null;
      if (_buses.isAnimating) sync();
      return;
    }
    final controller = _camera.mapController;
    final camera = controller.camera;
    final target = _camera.clearCentreFor(at, camera.zoom);
    var catchUp = _catchUp;
    if (catchUp == null) {
      final off =
          camera.latLngToScreenOffset(target) -
          camera.latLngToScreenOffset(camera.center);
      if (_glideOnResume || off.distance > followJump) {
        catchUp = _catchUp = (from: camera.center, start: now);
      }
    }
    _glideOnResume = false;
    var centre = target;
    if (catchUp != null) {
      final done = math.min(
        (now - catchUp.start).inMicroseconds / followGlide.inMicroseconds,
        1.0,
      );
      final t = Curves.easeInOut.transform(done);
      final from = catchUp.from;
      centre = LatLng(
        from.latitude + (target.latitude - from.latitude) * t,
        from.longitude + (target.longitude - from.longitude) * t,
      );
      if (done >= 1) _catchUp = null;
    }
    if (centre != camera.center) controller.move(centre, camera.zoom);
    if (_catchUp != null || _buses.isAnimating) sync();
  }

  void dispose() {
    _disposed = true;
    stop();
    _zoomSettle?.cancel();
    unawaited(_mapEvents?.cancel());
  }
}
