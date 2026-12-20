import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';

/// What the phone lets the app do with its location.
enum LocationAccess {
  /// Allowed while the app is in use.
  granted,

  /// Not allowed, and the system prompt can still ask.
  denied,

  /// Not allowed, and the system prompt will not ask again: only the
  /// phone's settings can change it.
  deniedForever,

  /// The phone's location services are off.
  servicesOff,
}

/// The device's location at the app's edge, so that tests never touch the
/// platform plugin.
abstract interface class LocationSource {
  /// Fixes closer than this to the last one passed on are dropped.
  static const distanceFilterMetres = 25;

  /// What is allowed now, without asking.
  Future<LocationAccess> checkAccess();

  /// Shows the system prompt where it still can, and answers what is
  /// allowed afterwards.
  Future<LocationAccess> requestAccess();

  /// Fixes while listened to, the first as soon as the device has one. An
  /// error (a timeout, no fix to be had, location services going off) does
  /// not end the stream.
  Stream<LatLng> positions();

  /// Opens the app's page in the phone's settings.
  Future<void> openAppSettings();
}

/// [LocationSource] over the geolocator plugin, foreground only.
class GeolocatorLocationSource implements LocationSource {
  const GeolocatorLocationSource();

  @override
  Future<LocationAccess> checkAccess() async {
    if (!await geo.Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.servicesOff;
    }
    return _access(await geo.Geolocator.checkPermission());
  }

  /// How old the phone's last known fix may be to show at once.
  static const lastKnownMaxAge = Duration(minutes: 2);

  /// How long the quick first fix may take before the stream carries on
  /// without it.
  static const quickFixTimeLimit = Duration(seconds: 10);

  @override
  Future<LocationAccess> requestAccess() async {
    // On the web the prompt must follow the tap with nothing slow between,
    // and the browser has no separate switch for location services.
    if (!kIsWeb && !await geo.Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.servicesOff;
    }
    final answer = _access(await geo.Geolocator.requestPermission());
    // On the web the plugin answers "denied forever" when the prompt fails
    // in any way: dismissed, timed out or no fix. The browser's own state
    // says whether the site is really blocked or can still ask.
    if (kIsWeb && answer == LocationAccess.deniedForever) {
      return _access(await geo.Geolocator.checkPermission());
    }
    return answer;
  }

  /// A fast first fix, then the ongoing ones:
  ///
  /// 1. on Android, the phone's last known fix if under [lastKnownMaxAge];
  /// 2. a quick coarse fix: `low` accuracy, which on the web is
  ///    `enableHighAccuracy: false`, a network fix that usually answers in
  ///    a second or two, and may come from the browser's cache;
  /// 3. the stream: `high` (GPS) on Android, `medium` on the web (again not
  ///    high accuracy, which on a desktop without GPS can take minutes and
  ///    is no help for finding stops behind a 25 m filter).
  @override
  Stream<LatLng> positions() async* {
    if (_isAndroid) {
      try {
        final last = await geo.Geolocator.getLastKnownPosition();
        if (last != null &&
            DateTime.now().difference(last.timestamp) < lastKnownMaxAge) {
          yield _latLng(last);
        }
      } on Object catch (error) {
        debugPrint('Location: no last known fix: $error');
      }
    }
    try {
      final quick = await geo.Geolocator.getCurrentPosition(
        locationSettings: kIsWeb
            ? geo.WebSettings(
                accuracy: geo.LocationAccuracy.low,
                maximumAge: lastKnownMaxAge,
                timeLimit: quickFixTimeLimit,
              )
            : const geo.LocationSettings(
                accuracy: geo.LocationAccuracy.low,
                timeLimit: quickFixTimeLimit,
              ),
      );
      yield _latLng(quick);
    } on Object catch (error) {
      debugPrint('Location: no quick fix: $error');
    }
    yield* geo.Geolocator.getPositionStream(
      locationSettings: kIsWeb
          ? geo.WebSettings(
              accuracy: geo.LocationAccuracy.medium,
              distanceFilter: LocationSource.distanceFilterMetres,
            )
          : const geo.LocationSettings(
              accuracy: geo.LocationAccuracy.high,
              distanceFilter: LocationSource.distanceFilterMetres,
            ),
    ).map(_latLng);
  }

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static LatLng _latLng(geo.Position position) =>
      LatLng(position.latitude, position.longitude);

  @override
  Future<void> openAppSettings() => geo.Geolocator.openAppSettings();

  static LocationAccess _access(geo.LocationPermission permission) =>
      switch (permission) {
        geo.LocationPermission.whileInUse ||
        geo.LocationPermission.always => LocationAccess.granted,
        geo.LocationPermission.deniedForever => LocationAccess.deniedForever,
        geo.LocationPermission.denied ||
        geo.LocationPermission.unableToDetermine => LocationAccess.denied,
      };
}
