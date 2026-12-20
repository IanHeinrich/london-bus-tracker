import 'package:bustracker_flutter/features/map/views/map/map_viewmodel.dart';
import 'package:bustracker_flutter/features/map/widgets/focus_mode_sheet/focus_mode_sheet.dart';
import 'package:bustracker_flutter/features/map/widgets/map_pill/map_pill.dart';
import 'package:bustracker_flutter/features/map/widgets/map_search/map_search.dart';
import 'package:bustracker_flutter/services/map_focus_service.dart';
import 'package:flutter/material.dart';

/// What a phone shows over the map: Nearby's search row, a pill while the
/// stream is down or the buses are zoomed out of, and the focus mode's
/// sheet, whose drag sets [MapViewModel.sheetExtent].
class PhoneOverlay extends StatelessWidget {
  const PhoneOverlay({super.key, required this.viewModel});

  final MapViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final focus = viewModel.focus;
    final nearby = focus is NearbyFocus;
    return Positioned.fill(
      child: Stack(
        children: [
          if (nearby) PhoneSearchBar(onSearch: viewModel.openSearch),
          if (viewModel.isReconnecting)
            MapPill(MapPill.reconnecting, belowSearch: nearby)
          else if (!viewModel.showBuses)
            const MapPill(MapPill.zoomHint, belowSearch: true),
          Positioned.fill(
            child: NotificationListener<DraggableScrollableNotification>(
              onNotification: (notification) {
                viewModel.sheetExtent.value = notification.extent;
                return false;
              },
              child: KeyedSubtree(
                key: ValueKey(focus),
                child: focusModeSheet(
                  focus,
                  mapCentre: viewModel.restingCentre,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
