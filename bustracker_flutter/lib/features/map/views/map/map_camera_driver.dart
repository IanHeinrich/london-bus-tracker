import 'dart:math' as math;

import 'package:flutter/animation.dart' show Curves;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart' show EdgeInsets, Offset, Rect, Size;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Moves the map's camera for the app, keeping what it brings into view in
/// the clear part of the map: above the sheet on a phone, right of the
/// side panel on a wide window.
class MapCameraDriver {
  MapCameraDriver({
    required ValueListenable<double> sheetExtent,
    required double? Function() sidePanelCover,
  }) : _sheetExtent = sheetExtent,
       _sidePanelCover = sidePanelCover;

  /// How long the camera takes to glide to the rider or the selection.
  static const glide = Duration(milliseconds: 300);

  /// How far inside the clear part of the map, as a fraction of each side,
  /// [keepInView] keeps a point.
  static const keepInViewMargin = 0.15;

  final ValueListenable<double> _sheetExtent;
  final double? Function() _sidePanelCover;

  final mapController = MapController();

  /// The map's camera as it last reported it; null until the map is laid
  /// out.
  MapCamera? get camera => _camera;
  MapCamera? _camera;

  int? _glideFrame;
  ({LatLng centre, double zoom})? _glideEnd;
  bool _disposed = false;

  /// Takes the map's camera; any move but the app's own stops a glide.
  void cameraChanged(MapCamera camera, {required bool byApp}) {
    _camera = camera;
    if (!byApp) stopGlide();
  }

  /// How much of a map of [size] the sheet or side panel covers, in
  /// pixels: the sheet's part of its height at the bottom, or the panel's
  /// width at the left.
  EdgeInsets covered(Size size) {
    final panel = _sidePanelCover();
    if (panel != null) return EdgeInsets.only(left: panel);
    return EdgeInsets.only(bottom: size.height * _sheetExtent.value);
  }

  /// The clear part of the map, beside the sheet or side panel, in screen
  /// pixels: above the sheet, or right of the panel.
  Rect clearArea(MapCamera camera) {
    final size = camera.nonRotatedSize;
    final panel = _sidePanelCover();
    if (panel != null) {
      return Rect.fromLTRB(
        math.min(panel, size.width),
        0,
        size.width,
        size.height,
      );
    }
    return Rect.fromLTWH(
      0,
      0,
      size.width,
      size.height * (1 - _sheetExtent.value),
    );
  }

  /// Moves the camera, if [point] is not well inside the clear part of the
  /// map as it stands, to put it in the middle of that part.
  void keepInView(LatLng point) {
    if (_camera == null) return;
    final camera = mapController.camera;
    final clear = clearArea(camera);
    final inner = Rect.fromLTRB(
      clear.left + clear.width * keepInViewMargin,
      clear.top + clear.height * keepInViewMargin,
      clear.left + clear.width * (1 - keepInViewMargin),
      clear.top + clear.height * (1 - keepInViewMargin),
    );
    if (inner.contains(camera.latLngToScreenOffset(point))) return;
    centreOn(point, camera.zoom);
  }

  /// The camera centre that puts [point] in the middle of the clear part of
  /// the map at [zoom].
  LatLng clearCentreFor(LatLng point, double zoom) {
    final camera = mapController.camera.withPosition(center: point, zoom: zoom);
    final size = camera.nonRotatedSize;
    final clear = clearArea(camera).center;
    // With the camera on [point], [point] is in the middle of the map; the
    // centre that puts it at [clear] is as far the other way from there.
    return camera.screenOffsetToLatLng(
      Offset(size.width - clear.dx, size.height - clear.dy),
    );
  }

  /// Moves the camera at once to [zoom] with [point] in the middle of the
  /// clear part of the map.
  void centreOn(LatLng point, double zoom) {
    stopGlide();
    mapController.move(clearCentreFor(point, zoom), zoom);
  }

  /// Glides the camera to [zoom] with [point] in the middle of the clear
  /// part of the map.
  void glideToClearCentre(LatLng point, double zoom) {
    if (_camera == null) return;
    glideTo(clearCentreFor(point, zoom), zoom);
  }

  /// Glides the zoom [by] levels about the middle of the clear part of the
  /// map, from where a glide under way ends. Returns whether it zooms: not
  /// before the map is laid out, nor past its zoom limits.
  bool zoomBy(double by) {
    if (_camera == null) return false;
    final end = _glideEnd;
    final current = mapController.camera;
    final from = end == null
        ? current
        : current.withPosition(center: end.centre, zoom: end.zoom);
    final zoom = from.clampZoom(from.zoom + by);
    if (zoom == from.zoom) return false;
    final point = from.screenOffsetToLatLng(clearArea(from).center);
    glideTo(clearCentreFor(point, zoom), zoom);
    return true;
  }

  /// Fits the camera to [fit], gliding there if [glide].
  void fit(CameraFit fit, {required bool glide}) {
    if (glide) {
      final target = fit.fit(mapController.camera);
      glideTo(target.center, target.zoom);
    } else {
      stopGlide();
      mapController.fitCamera(fit);
    }
  }

  /// Glides the camera to [centre] and [zoom] over [glide], a step each
  /// frame, timed by the frames' own timestamps.
  void glideTo(LatLng centre, double zoom) {
    stopGlide();
    _glideEnd = (centre: centre, zoom: zoom);
    final from = mapController.camera;
    final startCentre = from.center;
    final startZoom = from.zoom;
    Duration? start;
    void step(Duration now) {
      _glideFrame = null;
      if (_disposed) return;
      final began = start ??= now;
      final done = math.min(
        (now - began).inMicroseconds / glide.inMicroseconds,
        1.0,
      );
      final t = Curves.easeOut.transform(done);
      mapController.move(
        LatLng(
          startCentre.latitude + (centre.latitude - startCentre.latitude) * t,
          startCentre.longitude +
              (centre.longitude - startCentre.longitude) * t,
        ),
        startZoom + (zoom - startZoom) * t,
      );
      if (done < 1) {
        _glideFrame = SchedulerBinding.instance.scheduleFrameCallback(step);
      } else {
        _glideEnd = null;
      }
    }

    _glideFrame = SchedulerBinding.instance.scheduleFrameCallback(step);
  }

  void stopGlide() {
    _glideEnd = null;
    final frame = _glideFrame;
    if (frame == null) return;
    SchedulerBinding.instance.cancelFrameCallbackWithId(frame);
    _glideFrame = null;
  }

  void dispose() {
    _disposed = true;
    stopGlide();
    mapController.dispose();
  }
}
