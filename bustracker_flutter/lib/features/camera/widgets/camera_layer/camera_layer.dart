import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart' show TrafficCamera;
import 'package:bustracker_flutter/features/camera/camera_text.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_layer/camera_marker.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart'
    show BusHits;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// TfL's traffic cameras on the map, and taps on them reported by camera id
/// to [onTap].
///
/// The [selectedId] camera stands out; the one [hovered] names, on the map
/// or from a sheet's row, gets a ring.
///
/// The markers fade in over [fadeIn] when they first show, so they do not
/// stand on the blank map ahead of its tiles.
///
/// [cameras] show from [minZoom] in. With [nearestInView], as on Nearby,
/// only those in view show, nearest the middle first: below [markerZoom]
/// as dots, at most [maxDots], and from it as markers, at most [maxShown].
/// A dot ([TrafficCameraDot]) is the marker ([TrafficCameraMarker]) in
/// miniature. The selected camera is a marker at any zoom.
///
/// Each marker's key is [keyFor] its camera id, and each dot's [dotKeyFor].
///
/// A tap that [busHits] finds a bus at goes to [onBusTap] instead: the buses
/// drawn over the cameras win. A mouse pointer coming into and leaving a
/// marker or dot is reported to [onHover] by camera id.
///
/// The markers are built again only when the cameras shown, the selection,
/// the colours or whether the zoom is past [markerZoom] change, so a pan
/// alone hands flutter_map the same layer.
///
/// Named for TfL's cameras, not flutter_map's `MapCamera`, the map's view.
class TrafficCameraLayer extends StatefulWidget {
  const TrafficCameraLayer({
    super.key,
    required this.cameras,
    this.selectedId,
    this.minZoom = 0,
    this.nearestInView = false,
    required this.onTap,
    required this.busHits,
    required this.onBusTap,
    this.onHover,
    this.hovered,
  });

  static const maxShown = 60;
  static const maxDots = 200;
  static const markerZoom = 16.0;

  static const fadeIn = Duration(milliseconds: 200);

  final List<TrafficCamera> cameras;
  final String? selectedId;
  final double minZoom;
  final bool nearestInView;
  final ValueChanged<String> onTap;

  final BusHits busHits;
  final ValueChanged<String> onBusTap;

  /// A mouse pointer came into (true) or left (false) a camera's marker.
  final void Function(String cameraId, bool inside)? onHover;

  /// The camera a mouse pointer is over, on the map or in a sheet's row.
  final ValueListenable<String?>? hovered;

  static Key keyFor(String cameraId) => ValueKey('traffic-camera:$cameraId');

  static Key dotKeyFor(String cameraId) =>
      ValueKey('traffic-camera-dot:$cameraId');

  @override
  State<TrafficCameraLayer> createState() => _TrafficCameraLayerState();
}

class _TrafficCameraLayerState extends State<TrafficCameraLayer>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: TrafficCameraLayer.fadeIn,
  );

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  /// The layer last built, and what it was built from, with the cameras
  /// shown as first handed over: the same list while it holds the same.
  Widget? _built;
  Object? _builtFrom;
  List<TrafficCamera> _shown = const [];

  /// Each camera's facing, read once.
  final _facings = Expando<({CameraFacing? facing})>();

  late MapCamera _camera;

  CameraFacing? _facingOf(TrafficCamera camera) => (_facings[camera] ??= (
    facing: readCameraView(camera.view).facing,
  )).facing;

  @override
  Widget build(BuildContext context) {
    final camera = _camera = MapCamera.of(context);
    final palette = context.palette;
    final widget = this.widget;
    final dotted =
        widget.nearestInView && camera.zoom < TrafficCameraLayer.markerZoom;
    final List<TrafficCamera> shown;
    if (camera.zoom < widget.minZoom) {
      shown = const [];
    } else if (widget.nearestInView) {
      shown = _nearest(
        camera,
        widget.cameras,
        limit: dotted
            ? TrafficCameraLayer.maxDots
            : TrafficCameraLayer.maxShown,
      );
    } else {
      shown = widget.cameras;
    }
    if (!listEquals(shown, _shown)) _shown = shown;
    final from = (
      _shown,
      dotted,
      widget.selectedId,
      palette,
      widget.onTap,
      widget.busHits,
      widget.onBusTap,
      widget.onHover,
      widget.hovered,
    );
    final built = _built;
    if (built != null && from == _builtFrom) return built;
    _builtFrom = from;
    if (shown.isEmpty) return _built = const SizedBox.shrink();
    // The selected camera last, so it is drawn over the others.
    final ordered = [
      for (final one in shown)
        if (one.cameraId != widget.selectedId) one,
      for (final one in shown)
        if (one.cameraId == widget.selectedId) one,
    ];
    if (_fade.isDismissed && !_fade.isAnimating) _fade.forward();
    return _built = FadeTransition(
      opacity: _fade,
      child: MarkerLayer(
        markers: [
          for (final one in ordered)
            if (dotted && one.cameraId != widget.selectedId)
              _dot(one)
            else
              _marker(one),
        ],
      ),
    );
  }

  /// The cameras in [camera]'s view, nearest its middle first, at most
  /// [limit].
  static List<TrafficCamera> _nearest(
    MapCamera camera,
    List<TrafficCamera> cameras, {
    required int limit,
  }) {
    final bounds = camera.visibleBounds;
    final centre = camera.center;
    final shrink = math.cos(centre.latitude * math.pi / 180);
    double distance(TrafficCamera one) {
      final dLat = one.lat - centre.latitude;
      final dLon = (one.lon - centre.longitude) * shrink;
      return dLat * dLat + dLon * dLon;
    }

    final inView = [
      for (final one in cameras)
        if (bounds.contains(LatLng(one.lat, one.lon))) one,
    ];
    if (inView.length > limit) {
      inView.sort((a, b) => distance(a).compareTo(distance(b)));
      return inView.sublist(0, limit);
    }
    return inView;
  }

  Marker _marker(TrafficCamera camera) {
    final selected = camera.cameraId == widget.selectedId;
    final side = TrafficCameraMarker.sideOf(selected: selected);
    return Marker(
      key: TrafficCameraLayer.keyFor(camera.cameraId),
      point: LatLng(camera.lat, camera.lon),
      width: side,
      height: side,
      child: TrafficCameraMarker(
        camera: camera,
        facing: _facingOf(camera),
        selected: selected,
        hovered: widget.hovered,
        onTap: () => widget.onTap(camera.cameraId),
        onTapAt: (at) =>
            _onTapAt(camera, at, target: TrafficCameraMarker.target),
        onHover: _hoverFor(camera),
      ),
    );
  }

  Marker _dot(TrafficCamera camera) => Marker(
    key: TrafficCameraLayer.dotKeyFor(camera.cameraId),
    point: LatLng(camera.lat, camera.lon),
    width: TrafficCameraDot.target,
    height: TrafficCameraDot.target,
    child: TrafficCameraDot(
      camera: camera,
      facing: _facingOf(camera),
      hovered: widget.hovered,
      onTap: () => widget.onTap(camera.cameraId),
      onTapAt: (at) => _onTapAt(camera, at, target: TrafficCameraDot.target),
      onHover: _hoverFor(camera),
    ),
  );

  /// A tap [at] a point of [camera]'s tap target, of side [target]: the
  /// bus drawn there if any, else the camera.
  void _onTapAt(TrafficCamera camera, Offset at, {required double target}) {
    final plate = widget.busHits.underTap(
      at,
      camera: _camera,
      marker: LatLng(camera.lat, camera.lon),
      target: target,
    );
    if (plate == null) {
      widget.onTap(camera.cameraId);
    } else {
      widget.onBusTap(plate);
    }
  }

  ValueChanged<bool>? _hoverFor(TrafficCamera camera) {
    final onHover = widget.onHover;
    if (onHover == null) return null;
    return (inside) => onHover(camera.cameraId, inside);
  }
}
