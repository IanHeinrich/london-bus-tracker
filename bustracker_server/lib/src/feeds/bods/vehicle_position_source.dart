import 'package:bustracker_core/bustracker_core.dart'
    show GeoPoint, RouteDirection;

/// One vehicle's latest fix as the live feed reports it, normalised.
class VehicleFix {
  const VehicleFix({
    required this.plate,
    required this.lineId,
    required this.lineName,
    required this.position,
    required this.recordedAt,
    this.direction,
    this.bearing,
    this.destinationRef,
    this.destinationName,
  });

  /// The registration plate (SIRI `VehicleRef`), e.g. `LTZ1521`. TfL's
  /// `vehicleId` is the same value.
  final String plate;

  /// The network line id: the published name lowercased, e.g. `73` or `n73`,
  /// to match TfL's line ids.
  final String lineId;

  /// The public route name as published (`PublishedLineName`), e.g. `N73`.
  final String lineName;

  final GeoPoint position;

  /// When the fix was taken (`RecordedAtTime`), in UTC.
  final DateTime recordedAt;

  /// From `DirectionRef`: 1 is taken as outbound and 2 as inbound. Only a
  /// hint; the map matcher decides.
  final RouteDirection? direction;

  /// Degrees clockwise from north, quantised to 45 by the feed.
  final double? bearing;

  /// NaPTAN id of the trip's last stop (`DestinationRef`).
  final String? destinationRef;

  /// The destination as shown on the bus (`DestinationName`), sometimes
  /// truncated by the feed.
  final String? destinationName;

  @override
  String toString() => 'VehicleFix($plate, $lineId, $recordedAt, $position)';
}

/// One response from the live feed.
class VehicleBatch {
  const VehicleBatch({
    required this.responseTimestamp,
    required this.fixes,
    this.skipped = 0,
  });

  /// When the feed built the response (`ResponseTimestamp`), in UTC.
  final DateTime responseTimestamp;

  /// Every usable vehicle in the response, parked ones with hours-old fixes
  /// included. Filtering by age is the caller's decision.
  final List<VehicleFix> fixes;

  /// Vehicles left out because a required field was missing or unreadable.
  final int skipped;
}

/// The live vehicle positions feed.
///
/// An interface so a feed change (iBus's replacement, say) is a new adapter,
/// and so tests replay recorded responses instead of reaching the network.
abstract interface class VehiclePositionSource {
  /// The feed's current response.
  Future<VehicleBatch> fetch();
}
