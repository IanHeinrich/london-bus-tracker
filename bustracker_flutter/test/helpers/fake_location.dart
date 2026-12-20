import 'dart:async';

import 'package:bustracker_flutter/services/location_source.dart';
import 'package:latlong2/latlong.dart';

/// The device's location at the app's edge.
///
/// [access] is what a check answers. The system prompt answers [onRequest]
/// and leaves [access] at it, as the phone remembers the choice. While
/// [checkError] or [requestError] is set, a check or prompt throws it
/// instead, as the plugin does when a prompt is already showing.
///
/// Like the plugin, every `positions()` listens to one shared broadcast of
/// fixes, and the device keeps updating while any listener is left:
/// [listeners] counts them. A new listener gets [position] first when one
/// is set; [moveTo] sends more, and [failFixes] fails them for every
/// listener without ending anyone's subscription. Defaults to allowed with
/// no fix yet.
class FakeLocation implements LocationSource {
  FakeLocation({
    this.access = LocationAccess.granted,
    LocationAccess? onRequest,
    this.position,
  }) : onRequest = onRequest ?? access;

  LocationAccess access;
  LocationAccess onRequest;

  /// Thrown by every check or prompt while set.
  Object? checkError;
  Object? requestError;

  /// The device's last fix, sent first to each new listener.
  LatLng? position;

  /// How many times the app checked, prompted and opened settings.
  int checks = 0;
  int requests = 0;
  int settingsOpened = 0;

  /// How many subscriptions to the fixes are open.
  int listeners = 0;

  final _fixes = StreamController<LatLng>.broadcast();

  /// Moves the device to [to], sending a fix to every listener.
  void moveTo(LatLng to) {
    position = to;
    _fixes.add(to);
  }

  /// Fails the fixes, as location services going off does.
  void failFixes(Object error) => _fixes.addError(error);

  @override
  Future<LocationAccess> checkAccess() async {
    checks++;
    final error = checkError;
    if (error != null) throw error;
    return access;
  }

  @override
  Future<LocationAccess> requestAccess() async {
    requests++;
    final error = requestError;
    if (error != null) throw error;
    if (access == LocationAccess.denied) access = onRequest;
    return access;
  }

  @override
  Stream<LatLng> positions() => Stream.multi((out) {
    listeners++;
    final fixes = _fixes.stream.listen(out.add, onError: out.addError);
    final at = position;
    if (at != null) out.add(at);
    out.onCancel = () {
      listeners--;
      return fixes.cancel();
    };
  });

  @override
  Future<void> openAppSettings() async => settingsOpened++;
}
