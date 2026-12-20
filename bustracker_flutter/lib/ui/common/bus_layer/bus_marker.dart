import 'package:bustracker_flutter/ui/common/bus_layer/bus_sprites.dart'
    show BadgeSlot;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:latlong2/latlong.dart';

/// How a bus marker looks.
///
/// "Selected", "ends early" and "zoomed out" are not here: they combine
/// with any of these, so the layer is told which bus is selected,
/// [BusMarker] carries the second, and the layer chooses dots by zoom.
enum BusVariant {
  /// Moving, GPS under 90 s old.
  live,

  /// On the selected route, in its chosen direction: filled in the line's
  /// colour ([BusMarker.fill]), or the accent without one.
  route,

  /// On the selected route, the other direction: outlined in the line's
  /// colour, or the accent without one.
  routeAlt,

  /// A night route (N73 …) while nothing is focused: indigo.
  night,

  /// Not moved for 3+ minutes away from a stop: amber.
  stuck,

  /// Predicted by TfL with no live GPS: dashed outline. Reserved: no live
  /// bus is drawn so yet, only those of the layer's stress fleet.
  ghost,

  /// Not live: the last GPS fix is over 90 s old, the bus is held past the
  /// extrapolation horizon, or the stream is down. A faded live marker
  /// with a no-location tag (`Icons.location_off`).
  stale;

  /// Whether a focused line's colour ([BusMarker.fill]) replaces the
  /// variant's own: not where the variant's colour is what it says.
  bool get takesLineColour => switch (this) {
    live || stale || route || routeAlt => true,
    night || stuck || ghost => false,
  };
}

/// One bus as the layer draws it in one frame: a render value, not a model.
@immutable
class BusMarker {
  const BusMarker({
    required this.id,
    required this.label,
    required this.position,
    required this.heading,
    this.variant = BusVariant.live,
    this.endsEarly = false,
    this.opacity = 1,
    this.fill,
    this.slot,
    this.catchingUp = false,
    this.recalibration,
  });

  /// Stable across frames: taps report it, and selection matches on it.
  final String id;

  /// The route number in the badge.
  final String label;
  final LatLng position;

  /// Direction of travel in degrees clockwise from north.
  final double heading;
  final BusVariant variant;

  /// Terminates before the route end: a small tag on the badge.
  final bool endsEarly;

  /// Multiplies the variant's own opacity, for fading buses in and out.
  final double opacity;

  /// The line's colour while a stop, route or bus is focused: fills a live,
  /// stale or route badge and outlines a routeAlt one. Null for the
  /// variant's own colours.
  final Color? fill;

  /// Where the painter keeps this bus's badge between frames, held by the
  /// provider for the bus's life; null to look the badge up each frame.
  final BadgeSlot? slot;

  /// Sliding along its line to catch up with a large correction, much
  /// faster than a bus moves.
  final bool catchingUp;

  /// How far through its recalibration pulse, a ring drawn around it, the
  /// bus is, from 0 to 1; null when none runs.
  final double? recalibration;
}
