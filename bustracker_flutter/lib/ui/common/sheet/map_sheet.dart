import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// The bottom sheet over the map that every focus mode fills: a card with a
/// drag handle, dragged between [minSize] and [maxSize] of the screen's
/// height, starting at [initialSize]. [children] scroll inside it.
///
/// The map keeps the part above [initialFraction] of the screen clear when
/// it brings a bus or stop into view.
///
/// On a wide window it is instead a [SidePanelCard] filling the side panel
/// the map screen places it in, with no handle; [children] scroll inside it
/// the same way.
class MapSheet extends StatelessWidget {
  const MapSheet({
    super.key,
    required this.children,
    this.initialSize = initialFraction,
    this.minSize = 0.15,
    this.maxSize = 0.9,
  });

  /// How much of the screen a sheet covers when it opens.
  static const initialFraction = 0.4;

  /// The space around a phone sheet's content at its sides and bottom.
  static const padding = 16.0;

  /// How far below a phone sheet's top edge its content starts: the space
  /// above the drag handle, the handle and the gap under it.
  static const handleSpace = _aboveHandle + _handleHeight + _belowHandle;
  static const _aboveHandle = 10.0;
  static const _handleHeight = 5.0;
  static const _belowHandle = 12.0;

  /// About how tall a sheet's header row is: a [MapSheetHeader] with a
  /// subtitle, beside its buttons.
  static const headerHeight = 64.0;

  final List<Widget> children;
  final double initialSize;
  final double minSize;
  final double maxSize;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (isWideLayout(context)) {
      return SidePanelCard(
        child: ListView(
          padding: EdgeInsets.all(SidePanelSize.of(context).padding),
          children: children,
        ),
      );
    }
    return DraggableScrollableSheet(
      initialChildSize: initialSize,
      minChildSize: minSize,
      maxChildSize: maxSize,
      builder: (context, controller) {
        final list = ListView(
          controller: controller,
          padding: EdgeInsets.fromLTRB(
            padding,
            _aboveHandle,
            padding,
            padding + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Center(
              child: Container(
                width: 40,
                height: _handleHeight,
                margin: const EdgeInsets.only(bottom: _belowHandle),
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            ...children,
          ],
        );
        final scrolling = ScrollConfiguration.of(context);
        return Material(
          color: palette.card,
          elevation: 8,
          shadowColor: palette.busMarkers.shadow,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          clipBehavior: Clip.antiAlias,
          // A narrow browser window has no touch to drag the sheet with,
          // so there the mouse drags it too.
          child: kIsWeb
              ? ScrollConfiguration(
                  behavior: scrolling.copyWith(
                    dragDevices: {
                      ...scrolling.dragDevices,
                      PointerDeviceKind.mouse,
                    },
                  ),
                  child: list,
                )
              : list,
        );
      },
    );
  }
}

/// The card a wide window's side panel shows its content on: a sheet's, or
/// the search results.
class SidePanelCard extends StatelessWidget {
  const SidePanelCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      elevation: 8,
      shadowColor: palette.busMarkers.shadow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// A sheet's title row: [title] large on the left, then [trailing].
/// Tapping the title and subtitle calls [onTitleTap], which the focus
/// sheets use to bring their selection back into view.
class MapSheetHeader extends StatelessWidget {
  const MapSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTitleTap,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final trailing = this.trailing;
    final onTitleTap = this.onTitleTap;
    // A short wide window, a phone on its side, starts the list higher.
    final short = isWideLayout(context) && SidePanelSize.of(context).short;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: short ? 18 : 22,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: EdgeInsets.only(top: short ? 2 : 4),
            child: Text(
              subtitle,
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            ),
          ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: onTitleTap == null
              ? heading
              : Semantics(
                  button: true,
                  hint: 'Show on the map',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onTitleTap,
                    child: heading,
                  ),
                ),
        ),
        ?trailing,
      ],
    );
  }
}
