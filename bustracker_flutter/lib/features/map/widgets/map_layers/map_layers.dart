import 'dart:math' as math;

import 'package:bustracker_flutter/features/camera/widgets/camera_layer/camera_layer.dart';
import 'package:bustracker_flutter/features/map/views/map/map_viewmodel.dart';
import 'package:bustracker_flutter/features/map/views/map/viewport_loader.dart';
import 'package:bustracker_flutter/features/map/widgets/location_dot/location_dot.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/selected_stop_layer.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_hover_ring.dart';
import 'package:bustracker_flutter/features/map/widgets/stop_layer/stop_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/hover_line_layer/hover_line_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/line_bundle_layer/line_bundle_layer.dart';
import 'package:bustracker_flutter/features/route/widgets/route_line_layer/route_line_layer.dart';
import 'package:bustracker_flutter/features/map/widgets/app_map/app_map.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_layer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The map and what the focus mode draws on it, bottom to top: route
/// lines, traffic cameras, stops, the rider, the buses and the focused
/// stop. On a phone it is laid out as if the screen ended at the sheet's
/// top, so the map's attribution line sits above the sheet.
class MapLayers extends StatelessWidget {
  const MapLayers({super.key, required this.viewModel, required this.wide});

  final MapViewModel viewModel;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final drawing = viewModel.drawing;
    final hover = viewModel.hover;
    final routeLines = drawing.routeLines;
    final plainLines = drawing.plainLines;
    final bundledLines = drawing.bundledLines;
    final trafficCameras = drawing.trafficCameras;
    return _AboveSheet(
      sheetExtent: viewModel.sheetExtent,
      wide: wide,
      child: MapHoverRegion(
        hover: hover,
        child: AppMap(
          controller: viewModel.mapController,
          initialCenter: MapViewModel.initialCenter,
          initialZoom: MapViewModel.initialZoom,
          onCameraChanged: viewModel.onCameraChanged,
          children: [
            if (routeLines.isNotEmpty)
              HoverLineLayer(
                lines: routeLines,
                bus: hover.bus,
                lineOf: viewModel.hoverInfo.lineOf,
              ),
            if (plainLines.isNotEmpty) RouteLineLayer(lines: plainLines),
            if (bundledLines.isNotEmpty) LineBundleLayer(lines: bundledLines),
            // Traffic cameras: above the route lines, under the stops and
            // buses.
            TrafficCameraLayer(
              cameras: trafficCameras.cameras,
              minZoom: trafficCameras.minZoom,
              nearestInView: trafficCameras.nearestInView,
              selectedId: drawing.selectedTrafficCameraId,
              onTap: viewModel.onTrafficCameraTapped,
              busHits: viewModel.busHits,
              onBusTap: viewModel.onBusTapped,
              onHover: hover.mapCameraHovered,
              hovered: hover.camera,
            ),
            StopLayer(
              minZoom: ViewportLoader.nearbyMinZoom,
              stops: drawing.mapStops,
              dots: drawing.stopDots,
              dotColour: drawing.dotColour,
              onTap: viewModel.onStopTapped,
              busHits: viewModel.busHits,
              onBusTap: viewModel.onBusTapped,
              onHover: hover.mapStopHovered,
            ),
            StopHoverRing(stop: hover.stop, stopOf: viewModel.hoverInfo.stopOf),
            // Rebuilt alone for each fix, not the whole map.
            ListenableBuilder(
              listenable: viewModel.riderChanges,
              builder: (context, _) {
                final rider = viewModel.riderPosition;
                return rider == null
                    ? const SizedBox.shrink()
                    : LocationDot(position: rider);
              },
            ),
            BusLayer(
              buses: viewModel.buses,
              selectedId: drawing.selectedBusId,
              onTap: viewModel.onBusTapped,
              visible: viewModel.showBuses,
              hits: viewModel.busHits,
              hovered: hover.bus,
            ),
            // The focused stop sits above the buses, so a cluster of them
            // at the stop never hides it. Always in the list, if only as
            // nothing, or layers coming and going above and below the buses
            // at once would lose the bus layer its state.
            SelectedStopLayer(
              stop: drawing.selectedStop,
              onTap: viewModel.onStopTapped,
              onHover: hover.mapStopHovered,
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays [child], the map, out as if the screen ended at the top of the
/// sheet ([sheetExtent] of its height), so what the map keeps clear of the
/// screen's edge, such as its attribution line, sits above the sheet. A
/// [wide] window's side panel leaves the bottom edge clear already.
class _AboveSheet extends StatelessWidget {
  const _AboveSheet({
    required this.sheetExtent,
    required this.wide,
    required this.child,
  });

  final ValueListenable<double> sheetExtent;
  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ValueListenableBuilder<double>(
        valueListenable: sheetExtent,
        child: child,
        builder: (context, extent, child) {
          final media = MediaQuery.of(context);
          final covered = wide ? 0.0 : constraints.maxHeight * extent;
          return MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(
                bottom: math.max(media.padding.bottom, covered),
              ),
            ),
            child: child!,
          );
        },
      ),
    );
  }
}
