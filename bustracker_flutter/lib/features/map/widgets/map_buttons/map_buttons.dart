import 'package:bustracker_flutter/features/map/views/map/map_viewmodel.dart';
import 'package:bustracker_flutter/features/map/views/map/rider_locator.dart';
import 'package:bustracker_flutter/features/map/widgets/app_menu/app_menu.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The round buttons at the bottom right, just above the sheet as it is
/// dragged, or above the attribution line on a [wide] window: back to the
/// selection while it is out of view, zoom in and out on a [wide] window,
/// and the rider's location.
class MapButtons extends StatelessWidget {
  const MapButtons({super.key, required this.viewModel, required this.wide});

  /// What the rider is told when asking did not end in yes.
  static const notAllowedWeb =
      'Location wasn’t allowed. Tap again, or allow it in your browser’s site '
      'settings.';
  static const notAllowedPhone =
      'Location wasn’t allowed. Tap again, or allow it in Settings.';

  /// What the rider is told when the phone's location services are off.
  static const servicesOff =
      'Your phone’s location is off. Turn on location services to see '
      'where you are.';

  /// How far above the bottom the buttons sit on a wide window: clear of
  /// the attribution line in the corner.
  static const wideBottom = 36.0;

  /// How far above the sheet the buttons sit on a phone.
  static const aboveSheet = 12.0;

  /// How far the buttons sit from the map's right edge.
  static const edge = 16.0;

  final MapViewModel viewModel;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ValueListenableBuilder<double>(
        valueListenable: viewModel.sheetExtent,
        builder: (context, extent, _) {
          final bottom = wide
              ? MediaQuery.paddingOf(context).bottom + wideBottom
              : constraints.maxHeight * extent + aboveSheet;
          return Stack(
            children: [
              Positioned(
                right: edge,
                bottom: bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    if (viewModel.showRecentre)
                      FloatingActionButton.small(
                        heroTag: 'recentre',
                        tooltip: 'Back to selection',
                        onPressed: viewModel.recentre,
                        child: const Icon(Icons.filter_center_focus),
                      ),
                    if (wide) ...[
                      FloatingActionButton.small(
                        heroTag: 'zoom-in',
                        tooltip: 'Zoom in',
                        onPressed: () => viewModel.zoomBy(1),
                        child: const Icon(Icons.add),
                      ),
                      FloatingActionButton.small(
                        heroTag: 'zoom-out',
                        tooltip: 'Zoom out',
                        onPressed: () => viewModel.zoomBy(-1),
                        child: const Icon(Icons.remove),
                      ),
                    ],
                    FloatingActionButton.small(
                      heroTag: 'my-location',
                      tooltip: 'My location',
                      onPressed: () => _goToRider(context),
                      child: viewModel.isFindingRider
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                semanticsLabel: 'Finding your location',
                              ),
                            )
                          : Icon(
                              viewModel.isOnRider
                                  ? Icons.my_location
                                  : Icons.location_searching,
                            ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _goToRider(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final outcome = await viewModel.goToRider();
    if (outcome == MyLocationOutcome.servicesOff) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(servicesOff)));
      return;
    }
    if (outcome == MyLocationOutcome.notAllowed) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(kIsWeb ? notAllowedWeb : notAllowedPhone),
          ),
        );
      return;
    }
    if (outcome != MyLocationOutcome.needsSettings) return;
    messenger.hideCurrentSnackBar();
    // A web page cannot open the browser's settings, so it only says where
    // to look.
    if (kIsWeb) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Location is blocked. Allow it in your browser’s site settings.',
          ),
        ),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Location is off for this app.'),
        action: SnackBarAction(
          label: 'Open settings',
          onPressed: viewModel.openLocationSettings,
        ),
      ),
    );
  }
}

/// The button that opens the map's menu ([showAppMenu]).
class MapMenuButton extends StatelessWidget {
  const MapMenuButton({super.key});

  static const tooltip = 'Menu';

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      elevation: 3,
      shadowColor: palette.busMarkers.shadow,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        icon: const Icon(Icons.menu),
        onPressed: () => showAppMenu(context),
      ),
    );
  }
}
