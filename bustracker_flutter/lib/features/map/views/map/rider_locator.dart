import 'dart:math' as math;

import 'package:bustracker_flutter/features/map/views/map/bus_follower.dart';
import 'package:bustracker_flutter/features/map/views/map/map_camera_driver.dart';
import 'package:bustracker_flutter/services/location_service.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show Rect;
import 'package:flutter_map/flutter_map.dart';

/// What the my-location button did.
enum MyLocationOutcome {
  /// The camera is going to the rider.
  moved,

  /// Asked for the location, or waiting for a first fix; the camera goes
  /// to the rider when it comes.
  waiting,

  /// Location is off for the app for good: only the phone's settings can
  /// turn it on.
  needsSettings,

  /// Asked, and the answer was not yes: the prompt was dismissed, or never
  /// showed. Tapping again asks again.
  notAllowed,

  /// The phone's location services are off.
  servicesOff,
}

/// Takes the map to the rider: to their first fix on Nearby, once, and when
/// they ask ([goToRider]), asking for their location if it is not allowed
/// yet.
class RiderLocator {
  RiderLocator({
    required LocationService location,
    required MapCameraDriver camera,
    required BusFollower follower,
    required MapFocusService focus,
    required VoidCallback onChanged,
  }) : _location = location,
       _camera = camera,
       _follower = follower,
       _focus = focus,
       _onChanged = onChanged;

  /// The zoom the map goes to for the rider, at least.
  static const zoom = 16.0;

  /// How near the middle of the clear part the rider must be, in logical
  /// pixels, for the camera to count as on them.
  static const tolerance = 24.0;

  final LocationService _location;
  final MapCameraDriver _camera;
  final BusFollower _follower;
  final MapFocusService _focus;

  /// Called when [isFinding] or [isCentred] may answer differently.
  final VoidCallback _onChanged;

  bool _centredOnFirstFix = false;
  bool _goOnFix = false;
  bool _disposed = false;

  /// Whether the rider asked to go to their location and its first fix is
  /// still on its way.
  bool get isFinding => _goOnFix && _location.isFinding;

  /// Whether the rider is in the middle of [clear], the clear part of the
  /// map under [camera].
  bool isCentred(MapCamera camera, Rect clear) {
    final rider = _location.position;
    return rider != null &&
        (camera.latLngToScreenOffset(rider) - clear.center).distance <=
            tolerance;
  }

  void start() => _location.addListener(_onLocationChanged);

  /// Goes to the rider, or asks for their location and goes there when it
  /// comes.
  Future<MyLocationOutcome> goToRider() async {
    switch (_location.status) {
      case LocationStatus.granted:
        _goOnFix = true;
        return _afterAsking();
      // On the web the rider may have allowed the site in the browser's
      // settings since, which a page cannot open; asking again answers at
      // once if not.
      case LocationStatus.deniedForever when !kIsWeb:
        _goOnFix = false;
        return MyLocationOutcome.needsSettings;
      // Asked at once, as the answer to the tap, which a browser needs to
      // show its prompt. The flag is up first, so a fix that comes before
      // the answer moves the camera.
      case LocationStatus.deniedForever ||
          LocationStatus.unknown ||
          LocationStatus.rationale ||
          LocationStatus.denied ||
          LocationStatus.servicesOff:
        _goOnFix = true;
        await _location.request();
        // Gone with the map: nothing to move, and nothing to say.
        if (_disposed) return MyLocationOutcome.waiting;
        return _afterAsking();
    }
  }

  /// What the my-location button comes to with the location as it now
  /// stands: allowed, the camera goes to the rider, at once or at the first
  /// fix; otherwise it waits for nothing.
  MyLocationOutcome _afterAsking() {
    final status = _location.status;
    if (status != LocationStatus.granted) {
      _goOnFix = false;
      _onChanged();
      return switch (status) {
        LocationStatus.deniedForever => MyLocationOutcome.needsSettings,
        LocationStatus.servicesOff => MyLocationOutcome.servicesOff,
        _ => MyLocationOutcome.notAllowed,
      };
    }
    _leaveBus();
    // A fix that came while asking has moved the camera already.
    if (!_goOnFix) return MyLocationOutcome.moved;
    final position = _location.position;
    if (position == null) {
      _onChanged();
      return MyLocationOutcome.waiting;
    }
    _goOnFix = false;
    _camera.glideToClearCentre(position, zoom);
    return MyLocationOutcome.moved;
  }

  /// Going to the rider stops following a bus, as a pan does, until the
  /// rider asks for the selection back.
  void _leaveBus() {
    if (_focus.current is! BusFocus) return;
    _follower.pause();
    _onChanged();
  }

  /// Goes to the rider's first fix while on Nearby, once.
  void centreOnFirstFix() {
    final position = _location.position;
    final camera = _camera.camera;
    if (_centredOnFirstFix || position == null || camera == null) return;
    if (_focus.current is! NearbyFocus) return;
    _centredOnFirstFix = true;
    _camera.centreOn(position, math.max(camera.zoom, zoom));
  }

  void _onLocationChanged() {
    centreOnFirstFix();
    final position = _location.position;
    if (_goOnFix && position != null) {
      _goOnFix = false;
      _leaveBus();
      _camera.glideToClearCentre(position, zoom);
    }
    _onChanged();
  }

  void dispose() {
    _disposed = true;
    _location.removeListener(_onLocationChanged);
  }
}
