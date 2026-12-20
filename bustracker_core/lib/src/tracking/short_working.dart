import 'package:bustracker_core/src/tracking/vehicle_flag.dart';

/// The index in [stopNaptanIds] of the stop where a bus's trip ends early,
/// or null when it does not: the ends-early rule behind
/// [VehicleFlag.endsEarly].
///
/// [stopNaptanIds] are the stops of the direction the bus matched, in
/// calling order, and [stopS] their arc lengths along that direction's line
/// (null for a stop off the line), as `stopArcLengths` gives them. [busS] is
/// the bus's arc length on the same line. [destinationRef] is the NaPTAN id
/// of the trip's last stop (BODS `DestinationRef`). [terminusNaptanIds] are
/// the last stops of the direction's scheduled variants: a trip ending at
/// one of them runs a timetabled short route, which is not ending early.
///
/// The trip ends early at the first stop that is [destinationRef], comes
/// after the direction's first stop, has at least
/// [FlagThresholds.endsEarlyMinStops] stops after it, and lies ahead of
/// [busS]. A destination behind the bus is the next trip's, or a stale
/// one, and says nothing about this trip.
///
/// Throws an [ArgumentError] if [stopS] and [stopNaptanIds] differ in
/// length.
int? endsEarlyStopIndex({
  required List<String> stopNaptanIds,
  required List<double?> stopS,
  required double busS,
  required String? destinationRef,
  Set<String> terminusNaptanIds = const {},
  FlagThresholds thresholds = const FlagThresholds(),
}) {
  if (stopS.length != stopNaptanIds.length) {
    throw ArgumentError(
      'stopS has ${stopS.length} entries for ${stopNaptanIds.length} stops',
    );
  }
  if (destinationRef == null ||
      destinationRef.isEmpty ||
      terminusNaptanIds.contains(destinationRef)) {
    return null;
  }
  final lastAllowed = stopNaptanIds.length - 1 - thresholds.endsEarlyMinStops;
  for (var i = 1; i <= lastAllowed; i++) {
    if (stopNaptanIds[i] != destinationRef) continue;
    final s = stopS[i];
    if (s != null && s > busS) return i;
  }
  return null;
}
