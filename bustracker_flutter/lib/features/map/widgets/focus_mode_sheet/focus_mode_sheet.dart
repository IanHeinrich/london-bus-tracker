import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_sheet/camera_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/nearby_sheet/nearby_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/route_sheet.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

/// The sheet for [focus], Nearby's listing around [mapCentre]. Each changes
/// the focus through [MapFocusService]: push to go deeper, replace to
/// switch, reset to close.
Widget focusModeSheet(
  MapFocus focus, {
  required ValueListenable<LatLng> mapCentre,
}) => switch (focus) {
  NearbyFocus() => NearbySheet(mapCentre: mapCentre),
  StopFocus(:final naptanId) => StopSheet(naptanId: naptanId),
  RouteFocus(:final lineId, :final direction) => RouteSheet(
    lineId: lineId,
    direction: direction,
  ),
  BusFocus(:final plate, :final fromStop) => BusSheet(
    plate: plate,
    fromStop: fromStop,
  ),
  CameraFocus(:final cameraId, :final from) => CameraSheet(
    cameraId: cameraId,
    from: from,
  ),
};
