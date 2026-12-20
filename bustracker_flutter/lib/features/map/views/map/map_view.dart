import 'package:bustracker_flutter/features/map/views/map/map_viewmodel.dart';
import 'package:bustracker_flutter/features/map/widgets/dependencies_builder/dependencies_builder.dart';
import 'package:bustracker_flutter/features/map/widgets/map_buttons/map_buttons.dart';
import 'package:bustracker_flutter/ui/common/hover/map_hover.dart';
import 'package:bustracker_flutter/features/map/widgets/map_hover/map_hover_card.dart';
import 'package:bustracker_flutter/features/map/widgets/map_layers/map_layers.dart';
import 'package:bustracker_flutter/features/map/widgets/phone_overlay/phone_overlay.dart';
import 'package:bustracker_flutter/features/map/widgets/side_panel/side_panel.dart';
import 'package:bustracker_flutter/features/map/widgets/side_panel/side_panel_model.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:stacked/stacked.dart';

/// The one map, with the sheet for its focus mode over it. Back leaves the
/// focus mode before it leaves the map.
///
/// On a wide window the map fills it and the sheet is a side panel at the
/// left instead ([SidePanel]), with Nearby's search field at the panel's
/// top showing its results in the panel. A tab on the panel's edge
/// collapses it for a full map; the menu button sits at the map's top
/// right, and zoom buttons with the others at its bottom right. With a
/// keyboard, `/` searches and Esc goes back.
///
/// On a big window ([SidePanelSize.twoColumns]) the panel shows the focus
/// mode in a second column beside the mode it was opened from, such as a
/// bus beside the stop's arrivals. Choosing in the first column switches
/// the second; the second's X closes it.
///
/// With a mouse, the bus, stop or traffic camera under the pointer in the
/// sheet's lists or on the map is highlighted on the map
/// ([MapViewModel.hover]): a ring round a bus and a glow under its line, a
/// pulsing ring round a stop, a darker outline and cone on a camera. Over the
/// map the pointer also gets a card for it ([MapHoverCard]). Only the layer
/// concerned repaints as the highlight changes.
class MapView extends StackedView<MapViewModel> {
  const MapView({super.key});

  @override
  Widget builder(BuildContext context, MapViewModel viewModel, Widget? child) =>
      DependenciesBuilder(
        onDependencies: (context) =>
            viewModel.sidePanelCovers = _sidePanelCovers(context),
        builder: (context) => _screen(context, viewModel),
      );

  /// How much of the map the side panel covers on a wide window, or null
  /// on a phone's width.
  static SidePanelCovers? _sidePanelCovers(BuildContext context) {
    if (!isWideLayout(context)) return null;
    final safe = MediaQuery.paddingOf(context);
    final panel = SidePanelSize.of(context);
    return (
      one: safe.left + panel.cover,
      two: panel.twoColumns ? safe.left + panel.twoColumnCover : null,
      collapsed: safe.left,
    );
  }

  Widget _screen(BuildContext context, MapViewModel viewModel) {
    final wide = isWideLayout(context);
    final safe = MediaQuery.paddingOf(context);
    final panel = viewModel.panel;
    final hover = viewModel.hover;
    final hoverInfo = viewModel.hoverInfo;
    // Under another page, such as a dialog opened by a deep link, nothing
    // on the map may take the keyboard's focus from it. On top again, the
    // map screen takes the keys if nothing on it has them.
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    final focusable = !wide || panel.noteOnTop(onTop);
    if (wide && onTop) panel.claimKeysAfterFrame();
    return ListenableBuilder(
      listenable: panel,
      builder: (context, child) => PopScope(
        canPop: !viewModel.canPopFocus && !(wide && panel.searchOpen),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (wide) {
            panel.escape();
          } else {
            viewModel.popFocus();
          }
        },
        child: child!,
      ),
      // Only a wide window's map screen takes keys; on a phone this holds
      // no focus and adds nothing for a screen reader.
      child: Focus(
        focusNode: panel.keysFocus,
        canRequestFocus: wide,
        skipTraversal: true,
        includeSemantics: false,
        descendantsAreFocusable: focusable,
        onKeyEvent: wide ? (_, event) => _onKey(panel, event) : null,
        child: MapHoverScope(
          hover: hover,
          child: Scaffold(
            body: Stack(
              children: [
                MapLayers(viewModel: viewModel, wide: wide),
                MapHoverCard(
                  hover: hover,
                  busInfo: hoverInfo.busInfo,
                  stopInfo: hoverInfo.stopInfo,
                  cameraInfo: hoverInfo.cameraOf,
                  changes: hoverInfo.changes,
                  clear: (size) => Rect.fromLTRB(
                    wide ? (panel.cover ?? safe.left) : safe.left,
                    safe.top,
                    size.width - safe.right,
                    wide
                        ? size.height - safe.bottom
                        : size.height * (1 - viewModel.sheetExtent.value),
                  ),
                ),
                if (wide)
                  SidePanel(viewModel: viewModel)
                else
                  PhoneOverlay(viewModel: viewModel),
                MapButtons(viewModel: viewModel, wide: wide),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The map screen's keys on a wide window: `/` puts the typing in the
  /// search, unless it is already in a text field, and Esc closes the
  /// search or goes back one focus mode.
  KeyEventResult _onKey(SidePanelModel panel, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final bool done;
    final keyboard = HardwareKeyboard.instance;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      done = panel.escape();
    } else if (event.character == '/' &&
        !keyboard.isControlPressed &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        !_typing()) {
      done = panel.focusSearch();
    } else {
      done = false;
    }
    return done ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// Whether the keyboard's focus is in a text field.
  static bool _typing() {
    final context = FocusManager.instance.primaryFocus?.context;
    return context != null &&
        (context.widget is EditableText ||
            context.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  @override
  MapViewModel viewModelBuilder(BuildContext context) =>
      MapViewModel(buses: BusPositionsScope.of(context));

  @override
  void onViewModelReady(MapViewModel viewModel) => viewModel.onReady();
}
