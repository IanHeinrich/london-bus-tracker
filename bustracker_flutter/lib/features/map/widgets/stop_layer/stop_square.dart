import 'package:bustracker_client/bustracker_client.dart' show BusStop;
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// One stop's square: card-coloured with a dark letter, or for the focused
/// stop filled in the accent, which stands out on both map styles.
class StopSquare extends StatelessWidget {
  const StopSquare({
    super.key,
    required this.stop,
    required this.selected,
    required this.onTap,
    this.onHover,
  });

  /// The square's side, in logical pixels.
  static const size = 22.0;

  /// The square as a marker at [stop], keyed [StopLayer.keyFor] it.
  static Marker marker(
    BusStop stop, {
    required bool selected,
    required VoidCallback onTap,
    ValueChanged<bool>? onHover,
  }) => Marker(
    key: StopLayer.keyFor(stop.naptanId),
    point: LatLng(stop.lat, stop.lon),
    width: size + 6,
    height: size + 6,
    child: StopSquare(
      stop: stop,
      selected: selected,
      onTap: onTap,
      onHover: onHover,
    ),
  );

  /// What a screen reader says for [stop]'s marker.
  static String spoken(BusStop stop) {
    final letter = stop.stopLetter;
    return letter == null || letter.isEmpty
        ? 'Stop ${stop.name}'
        : 'Stop $letter ${stop.name}';
  }

  final BusStop stop;
  final bool selected;
  final VoidCallback onTap;

  /// A mouse pointer came into (true) or left (false) the square.
  final ValueChanged<bool>? onHover;

  /// The square's fill in [context]'s theme.
  static Color fillOf(BuildContext context, {required bool selected}) =>
      selected ? context.palette.busMarkers.accent : context.palette.card;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.busMarkers;
    final letter = stop.stopLetter;
    final fill = fillOf(context, selected: selected);
    final ink = selected ? colors.onAccent : colors.badge;
    final edge = selected ? colors.casing : colors.badge;
    return Semantics(
      button: true,
      selected: selected,
      label: spoken(stop),
      child: HoverRegion(
        onHover: onHover,
        target: stop.naptanId,
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: edge, width: selected ? 2 : 1.5),
              ),
              child: letter == null || letter.isEmpty
                  ? null
                  : ExcludeSemantics(
                      child: Text(
                        letter,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
