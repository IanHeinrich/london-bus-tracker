import 'dart:math' as math;

import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A short stretch of route ending at the rider's stop, with the bus
/// [stopsAway] stops before it: the last [shownStops] stops as ticks, the
/// rider's stop at the right end, and the bus as a dot (at the left edge
/// when further away than the strip shows).
///
/// Hidden from screen readers: it goes beside [describe]'s words, which say
/// the same.
class MiniRouteStrip extends StatelessWidget {
  const MiniRouteStrip({super.key, required this.stopsAway});

  /// As `StopArrival.stopsAway`: 0 at the stop, 1 when it is next.
  final int stopsAway;

  /// How many stops the strip shows before the rider's.
  static const shownStops = 6;

  /// "N stops away", or that the bus is at the stop.
  static String describe(int stopsAway) => switch (stopsAway) {
    <= 0 => 'At the stop',
    1 => '1 stop away',
    _ => '$stopsAway stops away',
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = palette.busMarkers;
    final ahead = math.min(math.max(stopsAway, 0), shownStops);
    return ExcludeSemantics(
      child: SizedBox(
        width: 84,
        height: 12,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const dot = 10.0;
            final usable = constraints.maxWidth - dot;
            double x(int stopsBefore) =>
                usable * (shownStops - stopsBefore) / shownStops;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: dot / 2,
                  right: dot / 2,
                  top: 5,
                  child: Container(height: 2, color: palette.border),
                ),
                for (var i = 1; i <= shownStops; i++)
                  Positioned(
                    left: x(i) + dot / 2 - 1,
                    top: 3,
                    child: Container(
                      width: 2,
                      height: 6,
                      color: palette.border,
                    ),
                  ),
                Positioned(
                  left: x(0) + dot / 2 - 4,
                  top: 2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: palette.card,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: colors.badge, width: 1.5),
                    ),
                  ),
                ),
                Positioned(
                  left: x(ahead),
                  top: 1,
                  child: Container(
                    width: dot,
                    height: dot,
                    decoration: BoxDecoration(
                      color: colors.badge,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.casing, width: 1.5),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
