import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Windows at least this wide, Material's expanded size class, get the wide
/// layout: the map's sheet becomes a side panel and pages keep a readable
/// width. Narrower is the phone layout.
const wideLayoutBreakpoint = 840.0;

/// Wide windows shorter than this, such as a phone on its side, get a
/// tighter side panel so its list starts higher.
const shortLayoutHeight = 500.0;

/// Wide windows at least this wide and [twoColumnMinHeight] tall can show
/// the side panel as two columns: each the panel's width, narrowed so the
/// map keeps [twoColumnMapShare] of the window's width beside them, and
/// only while that leaves each at least [SidePanelSize.minWidth]. At 1280
/// the columns are about 334 wide; from about 1600 they reach
/// [SidePanelSize.maxWidth].
const twoColumnMinWidth = 1280.0;

/// See [twoColumnMinWidth].
const twoColumnMinHeight = 600.0;

/// The least share of the window's width the map keeps beside two columns.
const twoColumnMapShare = 0.45;

/// Whether [context]'s window gets the wide layout.
bool isWideLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= wideLayoutBreakpoint;

/// The map's side panel on a wide window, sized for the window: a share of
/// its width between [minWidth] and [maxWidth], so a phone on its side or
/// a small tablet keeps most of the map and a desktop gets a roomy list.
@immutable
class SidePanelSize {
  const SidePanelSize._({
    required this.width,
    required this.inset,
    required this.padding,
    required this.short,
    required this.twoColumns,
    required this.columnWidth,
  });

  /// The panel for a window of [window] logical pixels.
  factory SidePanelSize.forWindow(Size window) {
    final short = window.height < shortLayoutHeight;
    final width = (window.width * widthFraction).clamp(minWidth, maxWidth);
    final inset = short ? 8.0 : 12.0;
    final columnWidth = math.min(
      width,
      (window.width * (1 - twoColumnMapShare) - 3 * inset) / 2,
    );
    return SidePanelSize._(
      width: width,
      inset: inset,
      padding: short ? 10 : 16,
      short: short,
      twoColumns:
          window.width >= twoColumnMinWidth &&
          window.height >= twoColumnMinHeight &&
          columnWidth >= minWidth,
      columnWidth: columnWidth,
    );
  }

  /// The panel for [context]'s window.
  factory SidePanelSize.of(BuildContext context) =>
      SidePanelSize.forWindow(MediaQuery.sizeOf(context));

  /// The share of the window's width the panel takes, within [minWidth]
  /// and [maxWidth].
  static const widthFraction = 0.3;
  static const minWidth = 320.0;
  static const maxWidth = 420.0;

  /// The panel's width.
  final double width;

  /// The panel's gap from the window's left, top and bottom edges, and the
  /// clear part of the map's from the panel.
  final double inset;

  /// The space inside the panel's card around its content.
  final double padding;

  /// Whether the window is shorter than [shortLayoutHeight], which tightens
  /// the panel and its header.
  final bool short;

  /// Whether the window has room for the panel as two columns of
  /// [columnWidth] side by side, a focus mode beside the one it was opened
  /// from: at least [twoColumnMinWidth] by [twoColumnMinHeight], with the
  /// map keeping [twoColumnMapShare] of the width and each column at least
  /// [minWidth]. Otherwise one column of [width] with back.
  final bool twoColumns;

  /// Each column's width when the panel shows [twoColumns]: [width], or
  /// less so the map keeps [twoColumnMapShare] of the window's width.
  final double columnWidth;

  /// How far from the safe area's left edge the open panel covers the map,
  /// with the gap the map keeps clear beside it.
  double get cover => inset + width + inset;

  /// How far two columns of [columnWidth], with their gaps, cover the map,
  /// as [cover] does one.
  double get twoColumnCover =>
      inset + columnWidth + inset + columnWidth + inset;
}

/// Holds a full-screen page's [child] to [maxWidth], centred at the top, so
/// a desktop window does not stretch it into lines nobody can read. On a
/// phone, narrower than [maxWidth], the child gets the full width.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, this.maxWidth = 560, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}
