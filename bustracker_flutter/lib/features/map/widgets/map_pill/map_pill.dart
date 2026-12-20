import 'package:bustracker_flutter/features/map/widgets/map_search/map_search.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A small pill at the top of the map: while the live stream is down, or
/// while Nearby is zoomed out past the buses. [belowSearch] puts it under
/// a phone's search row.
class MapPill extends StatelessWidget {
  const MapPill(this.text, {super.key, this.belowSearch = false});

  static const reconnecting = 'Reconnecting…';
  static const zoomHint = 'Zoom in to see live buses';

  /// The pill's top, below the safe area: under the search row and a gap
  /// as wide as the row's own above it, or near the top.
  static const belowSearchTop =
      PhoneSearchBar.top + SearchShell.fullHeight + PhoneSearchBar.top;
  static const top = 8.0;

  final String text;
  final bool belowSearch;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            margin: EdgeInsets.only(top: belowSearch ? belowSearchTop : top),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: palette.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
