import 'package:bustracker_client/bustracker_client.dart' show LiveVehicle;
import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:flutter/widgets.dart';

/// How the map's focus wants one bus drawn.
///
/// Stylers run for every bus on every frame, so they return styles made
/// ahead of time, such as the shared ones from [of], rather than new ones.
@immutable
class BusStyle {
  const BusStyle(this.variant, {this.endsEarly = false, this.fill});

  /// The shared style for [variant], tagged if [endsEarly].
  static BusStyle of(BusVariant variant, {bool endsEarly = false}) =>
      _styles[variant.index * 2 + (endsEarly ? 1 : 0)];

  static final _styles = [
    for (final variant in BusVariant.values) ...[
      BusStyle(variant),
      BusStyle(variant, endsEarly: true),
    ],
  ];

  final BusVariant variant;

  /// Whether to tag the badge as ending before the route's end.
  final bool endsEarly;

  /// The line's colour, as [BusMarker.fill].
  final Color? fill;
}

/// Decides how [vehicle] is drawn, or that it is not drawn (null). [stale]
/// says its position is not live: its GPS is old, it is held past the
/// extrapolation horizon, or the stream is down.
typedef BusStyler =
    BusStyle? Function(LiveVehicle vehicle, {required bool stale});
