import 'package:bustracker_flutter/features/map/widgets/map_buttons/map_buttons.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// The search field's hint.
const searchHint = 'Search stops or routes';

/// Nearby's search button, then the menu (appearance, attribution, privacy,
/// install), across the top of a phone's map. The button opens the search
/// page.
class PhoneSearchBar extends StatelessWidget {
  const PhoneSearchBar({super.key, required this.onSearch});

  /// The space above the row, below the safe area.
  static const top = 12.0;

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, top, 16, 0),
          child: Row(
            spacing: 10,
            children: [
              Expanded(
                child: SearchShell(
                  height: SearchShell.fullHeight,
                  onTap: onSearch,
                  child: Text(
                    searchHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      color: context.palette.muted,
                    ),
                  ),
                ),
              ),
              const MapMenuButton(),
            ],
          ),
        ),
      ),
    );
  }
}

/// The stadium card a search field sits in, a search icon at its start:
/// [child] beside it, then [trailing]. With [onTap] the whole card is one
/// Search button.
class SearchShell extends StatelessWidget {
  const SearchShell({
    super.key,
    required this.height,
    required this.child,
    this.trailing,
    this.onTap,
  });

  /// The card's height, and a shorter one for a short window's panel.
  static const fullHeight = 48.0;
  static const shortHeight = 40.0;

  final double height;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(Icons.search, size: 20, color: palette.muted),
          const SizedBox(width: 10),
          Expanded(child: child),
          ?trailing,
        ],
      ),
    );
    final onTap = this.onTap;
    if (onTap != null) {
      content = InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Semantics(
          button: true,
          label: 'Search',
          excludeSemantics: true,
          child: content,
        ),
      );
    }
    return Material(
      color: palette.card,
      elevation: 3,
      shadowColor: palette.busMarkers.shadow,
      shape: const StadiumBorder(),
      child: content,
    );
  }
}
