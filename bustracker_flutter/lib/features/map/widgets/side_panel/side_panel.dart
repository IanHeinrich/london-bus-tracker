import 'package:bustracker_flutter/features/map/views/map/map_viewmodel.dart';
import 'package:bustracker_flutter/features/map/widgets/focus_mode_sheet/focus_mode_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/map_buttons/map_buttons.dart';
import 'package:bustracker_flutter/features/map/widgets/map_pill/map_pill.dart';
import 'package:bustracker_flutter/features/map/widgets/map_search/map_search.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/side_panel/side_panel_model.dart';
import 'package:bustracker_flutter/features/search/widgets/search_results/search_results_list.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:bustracker_flutter/ui/common/sheet/side_panel_column.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What a wide window shows over the map: the side panel's columns at the
/// left, sized for the window ([SidePanelSize]), the tab on its edge that
/// collapses it, a pill over the map beside it while the stream is down or
/// the buses are zoomed out of, and the menu button at the map's top
/// right.
///
/// The panel shows the focus mode's sheet, or with
/// [SidePanelModel.twoColumns] the sheet of the mode under it and then its
/// own. Nearby's column has the search field at its top, and shows the
/// search's results in place of the sheet. Collapsed, the panel keeps its
/// sheets as they were for when it opens again. A sheet kept hidden,
/// collapsed or under the search's results, has its tickers off, which
/// also tells it to stop asking for live times.
class SidePanel extends StatelessWidget {
  const SidePanel({super.key, required this.viewModel});

  /// How far the menu button sits from the map's right edge.
  static const menuEdge = 12.0;

  final MapViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final size = SidePanelSize.of(context);
    final panel = viewModel.panel;
    return Positioned.fill(
      child: ListenableBuilder(
        listenable: panel,
        builder: (context, _) {
          final collapsed = panel.collapsed;
          final cover = panel.cover ?? safe.left;
          final stack = viewModel.focusStack;
          final two = panel.twoColumns;
          final first = stack.length - (two ? 2 : 1);
          final width = two ? size.columnWidth : size.width;
          return Stack(
            children: [
              // The pills centre over the part of the map beside the panel;
              // their own safe area adds the window's left inset.
              Padding(
                padding: EdgeInsets.only(left: cover - safe.left),
                child: viewModel.isReconnecting
                    ? const MapPill(MapPill.reconnecting)
                    : !viewModel.showBuses
                    ? const MapPill(MapPill.zoomHint)
                    : const SizedBox.shrink(),
              ),
              for (var level = first; level < stack.length; level++)
                Positioned(
                  key: ValueKey(('panel column', level - first)),
                  left:
                      safe.left +
                      size.inset +
                      (level - first) * (width + size.inset),
                  top: safe.top + size.inset,
                  bottom: safe.bottom + size.inset,
                  width: width,
                  child: TickerMode(
                    enabled: !collapsed,
                    child: Offstage(
                      offstage: collapsed,
                      child: ExcludeFocus(
                        excluding: collapsed,
                        child: SidePanelColumn(
                          second: level > first,
                          child: _column(size, level, stack[level]),
                        ),
                      ),
                    ),
                  ),
                ),
              _PanelTab(
                left: collapsed ? safe.left : cover - size.inset,
                collapsed: collapsed,
                onPressed: viewModel.togglePanel,
              ),
              Positioned(
                top: safe.top + size.inset,
                right: safe.right + menuEdge,
                child: const MapMenuButton(),
              ),
            ],
          );
        },
      ),
    );
  }

  /// One column, showing the sheet of [focus], the mode at [level] of the
  /// focus stack.
  Widget _column(SidePanelSize size, int level, MapFocus focus) {
    final panel = viewModel.panel;
    final nearby = focus is NearbyFocus;
    final searching = nearby && panel.searchOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nearby) ...[
          _PanelSearchField(panel: panel, size: size),
          SizedBox(height: size.inset),
        ],
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              TickerMode(
                enabled: !searching,
                child: Offstage(
                  offstage: searching,
                  child: ExcludeFocus(
                    excluding: searching,
                    child: KeyedSubtree(
                      key: panel.sheetKey(level),
                      child: focusModeSheet(
                        focus,
                        mapCentre: viewModel.restingCentre,
                      ),
                    ),
                  ),
                ),
              ),
              if (searching)
                SidePanelCard(
                  child: ListenableBuilder(
                    listenable: panel.search,
                    builder: (context, _) => SearchResultsList(
                      viewModel: panel.search,
                      padding: EdgeInsets.fromLTRB(
                        size.padding,
                        0,
                        size.padding,
                        size.padding,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Nearby's search field at the top of the side panel, which the rider
/// types in: its results show in the panel while it has focus or text. Up
/// and Down move through the results and Enter opens one; Esc closes the
/// search.
class _PanelSearchField extends StatelessWidget {
  const _PanelSearchField({required this.panel, required this.size});

  final SidePanelModel panel;
  final SidePanelSize size;

  KeyEventResult _onKey(KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final search = panel.search;
    final bool done;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.escape when event is KeyDownEvent:
        panel.closeSearch();
        done = true;
      case LogicalKeyboardKey.arrowDown when panel.searchOpen:
        done = search.moveHighlight(1);
      case LogicalKeyboardKey.arrowUp when panel.searchOpen:
        done = search.moveHighlight(-1);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter
          when event is KeyDownEvent && panel.searchOpen:
        done = search.openHighlighted();
      default:
        done = false;
    }
    return done ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => _onKey(event),
      child: SearchShell(
        height: size.short ? SearchShell.shortHeight : SearchShell.fullHeight,
        trailing: panel.searchOpen
            ? IconButton(
                tooltip: 'Close search',
                icon: const Icon(Icons.close, size: 20),
                onPressed: panel.closeSearch,
              )
            : const SizedBox(width: 16),
        child: TextField(
          controller: panel.searchField,
          focusNode: panel.searchFocus,
          textInputAction: TextInputAction.search,
          onChanged: panel.onSearchChanged,
          onSubmitted: (_) => panel.search.openHighlighted(),
          onTapOutside: (event) {
            // Nothing typed, a tap elsewhere closes the search; with text
            // the results stay, and a finger puts the phone's keyboard
            // away.
            if (panel.searchField.text.isEmpty) {
              panel.closeSearch();
            } else if (event.kind == PointerDeviceKind.touch) {
              panel.searchFocus.unfocus();
            }
          },
          style: const TextStyle(fontSize: 15),
          decoration: InputDecoration(
            hintText: searchHint,
            hintStyle: TextStyle(fontSize: 15, color: palette.muted),
            border: InputBorder.none,
            isDense: true,
          ),
        ),
      ),
    );
  }
}

/// The tab on the side panel's right edge that collapses it for a full
/// map, or, at the window's left edge, opens it again.
class _PanelTab extends StatelessWidget {
  const _PanelTab({
    required this.left,
    required this.collapsed,
    required this.onPressed,
  });

  final double left;
  final bool collapsed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.horizontal(right: Radius.circular(12)),
    );
    return Positioned(
      left: left,
      top: 0,
      bottom: 0,
      child: Center(
        child: Tooltip(
          message: collapsed ? 'Show panel' : 'Hide panel',
          child: Material(
            color: palette.card,
            elevation: 3,
            shadowColor: palette.busMarkers.shadow,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: onPressed,
              child: SizedBox(
                width: 28,
                height: 56,
                child: Icon(
                  collapsed ? Icons.chevron_right : Icons.chevron_left,
                  color: palette.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
