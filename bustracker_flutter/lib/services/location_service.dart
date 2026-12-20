import 'dart:async';

import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, distanceMetres;
import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:bustracker_flutter/services/location_source.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked/stacked.dart';

/// Where Nearby stands on the rider's location.
enum LocationStatus {
  /// Not yet checked.
  unknown,

  /// Never asked: Nearby explains why before the system prompt.
  rationale,

  /// Allowed; [LocationService.position] follows the rider.
  granted,

  /// Declined at the prompt or the rationale; Nearby uses the map centre
  /// and can ask again.
  denied,

  /// Declined for good; only the phone's settings can allow it.
  deniedForever,

  /// The phone's location services are off.
  servicesOff,
}

/// The rider's location for Nearby, in the foreground only.
///
/// [start] checks what is allowed. Never having asked, it shows the
/// rationale ([LocationStatus.rationale]) and waits for [request] or
/// [dismissRationale]; whether the rider has been asked is kept on the
/// device under [askedKey]. Allowed, it follows the device's fixes, passing
/// on only those at least [LocationSource.distanceFilterMetres] from the
/// last.
///
/// Going to the background stops the fixes; coming back checks again, so a
/// change made in the phone's settings is picked up.
///
/// A check or prompt the platform fails (one already showing, say) leaves
/// [status] as it was.
class LocationService with ListenableServiceMixin {
  LocationService({
    LocationSource? source,
    Future<SharedPreferences> Function()? preferences,
  }) : _source = source ?? const GeolocatorLocationSource(),
       _preferences = preferences ?? SharedPreferences.getInstance;

  final LocationSource _source;
  final Future<SharedPreferences> Function() _preferences;

  /// The device storage key recording that the rider has been asked.
  static const askedKey = 'location/asked';

  LocationStatus _status = LocationStatus.unknown;
  LatLng? _position;
  bool _started = false;
  ForegroundWatcher? _lifecycle;
  StreamSubscription<LatLng>? _fixes;

  /// Counts checks, so a slow one overtaken by a newer one is ignored.
  int _checks = 0;

  LocationStatus get status => _status;

  /// The rider's last fix while [status] is granted, or null.
  LatLng? get position => _position;

  /// Whether the rider's location is allowed but no fix has come yet.
  bool get isFinding => _status == LocationStatus.granted && _position == null;

  /// Checks what is allowed and starts following the rider if allowed.
  /// Once started, calls do nothing.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _lifecycle = ForegroundWatcher(onHide: _stopFixes, onShow: _onShow);
    await _check();
  }

  /// The rider chose to share their location: shows the system prompt.
  ///
  /// Nothing is awaited before the prompt, so a browser takes it as the
  /// answer to the rider's tap.
  Future<void> request() async {
    final check = ++_checks;
    final LocationAccess access;
    try {
      access = await _source.requestAccess();
    } on Object {
      return;
    } finally {
      await _markAsked();
    }
    if (check != _checks) return;
    _apply(access, asked: true);
  }

  /// The rider chose not to share their location, for now.
  Future<void> dismissRationale() async {
    await _markAsked();
    _checks++;
    _apply(LocationAccess.denied, asked: true);
  }

  /// Opens the phone's settings for the app.
  Future<void> openSettings() async {
    try {
      await _source.openAppSettings();
    } on Object {
      // Nothing opened; the notice stays for another try.
    }
  }

  /// Stops following the rider and listening to the lifecycle, until
  /// [start]. The last [status] and [position] stay.
  void dispose() {
    _checks++;
    _stopFixes();
    _lifecycle?.dispose();
    _lifecycle = null;
    _started = false;
  }

  Future<void> _check() async {
    final check = ++_checks;
    final LocationAccess access;
    try {
      access = await _source.checkAccess();
    } on Object {
      return;
    }
    final asked = await _wasAsked();
    if (check != _checks) return;
    _apply(access, asked: asked);
  }

  void _apply(LocationAccess access, {required bool asked}) {
    final status = switch (access) {
      LocationAccess.granted => LocationStatus.granted,
      LocationAccess.denied =>
        asked ? LocationStatus.denied : LocationStatus.rationale,
      LocationAccess.deniedForever => LocationStatus.deniedForever,
      LocationAccess.servicesOff => LocationStatus.servicesOff,
    };
    if (status == LocationStatus.granted) {
      if (_lifecycle?.isForeground ?? true) _startFixes();
    } else {
      _stopFixes();
      _position = null;
    }
    _status = status;
    notifyListeners();
  }

  void _startFixes() {
    if (_fixes != null) return;
    try {
      _fixes = _source.positions().listen(_onFix, onError: _onFixError);
    } on Object {
      _fixes = null;
    }
  }

  void _stopFixes() {
    unawaited(_fixes?.cancel());
    _fixes = null;
  }

  void _onFix(LatLng fix) {
    final last = _position;
    if (last != null &&
        distanceMetres(
              GeoPoint(last.latitude, last.longitude),
              GeoPoint(fix.latitude, fix.longitude),
            ) <
            LocationSource.distanceFilterMetres) {
      return;
    }
    _position = fix;
    notifyListeners();
  }

  /// A fix that failed, as a timeout or no fix to be had: the fixes go on,
  /// and what is allowed is checked again in case location went off.
  void _onFixError(Object error) {
    debugPrint('Location: fix failed: $error');
    unawaited(_check());
  }

  void _onShow() {
    if (_started) unawaited(_check());
  }

  Future<bool> _wasAsked() async {
    try {
      return (await _preferences()).getBool(askedKey) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> _markAsked() async {
    try {
      await (await _preferences()).setBool(askedKey, true);
    } on Object {
      // Not stored: the rationale shows again next run.
    }
  }
}
