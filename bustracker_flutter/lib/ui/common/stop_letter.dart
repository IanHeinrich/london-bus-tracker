import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A stop's letter (or a plain square for a stop with none), as the map
/// and the lists show it.
class StopLetter extends StatelessWidget {
  const StopLetter(this.letter, {super.key, this.size = 26});

  final String? letter;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.palette.busMarkers;
    final letter = this.letter;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.badge,
        borderRadius: BorderRadius.circular(size * 0.27),
      ),
      child: letter == null || letter.isEmpty
          ? null
          : Text(
              letter,
              maxLines: 1,
              style: TextStyle(
                fontSize: size * 0.46,
                fontWeight: FontWeight.w700,
                color: colors.onBadge,
              ),
            ),
    );
  }
}
