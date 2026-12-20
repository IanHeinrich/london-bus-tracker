import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/live_bus_positions.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_style.dart';
import 'package:flutter/painting.dart' show Color;

/// Draws only the buses on the lines in [colours], filled in their
/// colour, and the bus [plate] whatever its line. With [direction], those
/// running the other way are outlined. A bus that is not stale and is
/// flagged stuck is drawn amber, whichever way it runs.
BusStyler focusLinesStyler(
  Map<String, Color> colours, {
  RouteDirection? direction,
  String? plate,
}) {
  final styles = {
    for (final MapEntry(key: id, value: colour) in colours.entries)
      id: _LineStyles(colour, route: direction != null),
  };
  return (vehicle, {required stale}) {
    final line = styles[vehicle.lineId] ?? styles[vehicle.lineId.toLowerCase()];
    if (line == null) {
      return plate != null && vehicle.plate == plate
          ? LiveBusPositions.defaultStyle(vehicle, stale: stale)
          : null;
    }
    final endsEarly = vehicle.flags.contains(LiveVehicleFlag.endsEarly);
    if (stale) return endsEarly ? line.staleEndsEarly : line.stale;
    if (vehicle.flags.contains(LiveVehicleFlag.stuck)) {
      return endsEarly ? line.stuckEndsEarly : line.stuck;
    }
    final heading = vehicle.direction;
    if (direction != null && heading != null && heading != direction) {
      return endsEarly ? line.otherWayEndsEarly : line.otherWay;
    }
    return endsEarly ? line.mainEndsEarly : line.main;
  };
}

/// One line's bus styles in its colour, made once per focus so a styler
/// running every frame makes none.
class _LineStyles {
  _LineStyles(Color fill, {required bool route})
    : main = BusStyle(route ? BusVariant.route : BusVariant.live, fill: fill),
      mainEndsEarly = BusStyle(
        route ? BusVariant.route : BusVariant.live,
        endsEarly: true,
        fill: fill,
      ),
      otherWay = BusStyle(BusVariant.routeAlt, fill: fill),
      otherWayEndsEarly = BusStyle(
        BusVariant.routeAlt,
        endsEarly: true,
        fill: fill,
      ),
      stale = BusStyle(BusVariant.stale, fill: fill),
      staleEndsEarly = BusStyle(BusVariant.stale, endsEarly: true, fill: fill),
      stuck = BusStyle.of(BusVariant.stuck),
      stuckEndsEarly = BusStyle.of(BusVariant.stuck, endsEarly: true);

  final BusStyle main;
  final BusStyle mainEndsEarly;
  final BusStyle otherWay;
  final BusStyle otherWayEndsEarly;
  final BusStyle stale;
  final BusStyle staleEndsEarly;

  /// Amber whatever the line's colour.
  final BusStyle stuck;
  final BusStyle stuckEndsEarly;
}
