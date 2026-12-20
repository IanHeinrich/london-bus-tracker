import 'package:bustracker_flutter/features/map/widgets/app_menu/app_menu_model.dart';
import 'package:bustracker_flutter/features/map/widgets/install_guide/install_guide.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/layout.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// What a choice in the menu does once the menu has closed.
enum AppMenuAction { attribution, privacy, install }

/// The menu's width on a wide window.
const _wideMenuWidth = 320.0;

/// Opens the map's menu from the button whose [context] this is: a bottom
/// sheet on a phone, a menu under the button on a wide window. A choice
/// closes it first, then acts.
Future<void> showAppMenu(BuildContext context) async {
  final AppMenuAction? action;
  if (isWideLayout(context)) {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final below = Rect.fromPoints(
      button.localToGlobal(
        button.size.bottomLeft(Offset.zero),
        ancestor: overlay,
      ),
      button.localToGlobal(
        button.size.bottomRight(Offset.zero),
        ancestor: overlay,
      ),
    );
    action = await showMenu<AppMenuAction>(
      context: context,
      position: RelativeRect.fromRect(below, Offset.zero & overlay.size),
      constraints: const BoxConstraints.tightFor(width: _wideMenuWidth),
      items: const [_MenuPanel()],
    );
  } else {
    action = await showModalBottomSheet<AppMenuAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => const SingleChildScrollView(child: AppMenu()),
    );
  }
  if (action == null || !context.mounted) return;
  final actions = AppMenuActions();
  switch (action) {
    case AppMenuAction.attribution:
      actions.openAttribution();
    case AppMenuAction.privacy:
      await actions.openPrivacy();
    case AppMenuAction.install:
      await actions.install((state) => showInstallGuide(context, state));
  }
}

/// The menu itself: Appearance (System, Light or Dark), the map's Traffic
/// cameras switch, Attribution,
/// Privacy and, when the browser can, Install the app. Each choice closes
/// the menu with its [AppMenuAction].
class AppMenu extends StackedView<AppMenuModel> {
  const AppMenu({super.key});

  static const installText = 'Install the app';
  static const camerasText = 'Traffic cameras';

  @override
  Widget builder(BuildContext context, AppMenuModel viewModel, Widget? child) {
    void choose(AppMenuAction action) => Navigator.of(context).pop(action);
    final heading = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: context.palette.muted,
    );
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text('Appearance', style: heading),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            // No tick in the chosen segment, and each label on one line,
            // shrunk rather than broken mid-word in a narrow menu.
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                for (final (mode, label) in const [
                  (ThemeMode.system, 'System'),
                  (ThemeMode.light, 'Light'),
                  (ThemeMode.dark, 'Dark'),
                ])
                  ButtonSegment(
                    value: mode,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label, maxLines: 1, softWrap: false),
                    ),
                  ),
              ],
              selected: {viewModel.themeMode},
              onSelectionChanged: (selection) =>
                  viewModel.setThemeMode(selection.single),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text('Map', style: heading),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.videocam_outlined),
            title: const Text(camerasText),
            value: viewModel.camerasShown,
            onChanged: viewModel.setCamerasShown,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Attribution'),
            onTap: () => choose(AppMenuAction.attribution),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => choose(AppMenuAction.privacy),
          ),
          if (viewModel.canInstall)
            ListTile(
              leading: const Icon(Icons.install_mobile),
              title: const Text(installText),
              onTap: () => choose(AppMenuAction.install),
            ),
        ],
      ),
    );
  }

  @override
  AppMenuModel viewModelBuilder(BuildContext context) => AppMenuModel();
}

/// The menu as the one entry of a popup menu on a wide window.
class _MenuPanel extends PopupMenuEntry<AppMenuAction> {
  const _MenuPanel();

  @override
  double get height => kMinInteractiveDimension;

  @override
  bool represents(AppMenuAction? value) => false;

  @override
  State<_MenuPanel> createState() => _MenuPanelState();
}

class _MenuPanelState extends State<_MenuPanel> {
  @override
  Widget build(BuildContext context) => const AppMenu();
}
