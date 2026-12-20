import 'package:bustracker_core/src/tracking/vehicle_flag.dart';

/// Whether a bus at [s] may be shown [VehicleFlag.stuck]: the place rule
/// behind the flag, applied on top of the tracker's still run.
///
/// [s] is the bus's arc length on its matched direction's line, in metres,
/// [lineLength] that line's length, and [stopS] the arc lengths of the
/// direction's stops along it (null for a stop off the line), as
/// `stopArcLengths` gives them.
///
/// False within [FlagThresholds.stuckStopClearanceMetres] of any stop, or
/// within [FlagThresholds.stuckEndClearanceMetres] of either end of the
/// line: a bus there is dwelling, waiting time or on its stand. Also false
/// when no stop lies on the line, as a route without stops cannot say
/// whether the bus is at one.
bool stuckAllowedAt({
  required double s,
  required double lineLength,
  required Iterable<double?> stopS,
  FlagThresholds thresholds = const FlagThresholds(),
}) {
  final endClearance = thresholds.stuckEndClearanceMetres;
  if (s <= endClearance || s >= lineLength - endClearance) return false;
  var anyStop = false;
  for (final stop in stopS) {
    if (stop == null) continue;
    anyStop = true;
    if ((s - stop).abs() <= thresholds.stuckStopClearanceMetres) return false;
  }
  return anyStop;
}
