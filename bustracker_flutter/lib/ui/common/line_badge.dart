import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/theme/line_colours.dart';
import 'package:flutter/material.dart';

/// A line number in a small pill, as wide as its number needs: dark, or in
/// the line's [colour] while a stop, route or bus is focused.
class LineBadge extends StatelessWidget {
  const LineBadge(this.name, {super.key, this.colour});

  final String name;

  /// The line's colour in the focus, or null for the plain badge.
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.busMarkers;
    final colour = this.colour;
    final fill = colour ?? colors.badge;
    final ink = colour == null ? colors.onBadge : LineColours.textOn(colour);
    return Container(
      constraints: const BoxConstraints(minWidth: 32, minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(11),
      ),
      // Centred without stretching: a plain `alignment` would make the
      // pill as wide as a Wrap's whole line, or as tall as its row.
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Text(
          name,
          maxLines: 1,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
      ),
    );
  }
}
