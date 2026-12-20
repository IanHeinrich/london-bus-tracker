import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart' show RouteHeadways;
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/route_sheet_model.dart';
import 'package:bustracker_flutter/features/route/widgets/route_sheet/strip_placement.dart';
import 'package:bustracker_flutter/features/route/widgets/spacing_strip/spacing_strip.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/favourite_star.dart';
import 'package:bustracker_flutter/ui/common/line_status_notice.dart';
import 'package:bustracker_flutter/ui/common/sheet/sheet_close_button.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// A line in one direction: its name with a star, a toggle to the other
/// direction labelled by where each ends, the line's disruptions, and its
/// stops with the buses running between them and the gaps they leave.
class RouteSheet extends StackedView<RouteSheetModel> {
  const RouteSheet({super.key, required this.lineId, required this.direction});

  final String lineId;
  final RouteDirection direction;

  @override
  Widget builder(
    BuildContext context,
    RouteSheetModel viewModel,
    Widget? child,
  ) {
    final muted = TextStyle(color: context.palette.muted);
    final stops = viewModel.stops;
    final vehicles = viewModel.vehicles;
    final running = vehicles.length;
    final headways = viewModel.headways;
    final cameras = viewModel.cameras;
    return MapSheet(
      children: [
        MapSheetHeader(
          title: 'Route ${viewModel.lineName}',
          subtitle: summaryText(running, headways),
          onTitleTap: viewModel.showOnMap,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FavouriteStar(
                starred: viewModel.isStarred,
                onToggle: viewModel.toggleStar,
              ),
              SheetCloseButton(
                onClose: viewModel.close,
                onBack: viewModel.back,
              ),
            ],
          ),
        ),
        for (final (i, disruption) in viewModel.disruptions.indexed)
          Padding(
            // One line can have more than one status, each notice keyed
            // by its line.
            key: ValueKey('line-status:$i'),
            padding: const EdgeInsets.only(top: 8),
            child: LineStatusNotice(disruption),
          ),
        const SizedBox(height: 12),
        SegmentedButton<RouteDirection>(
          showSelectedIcon: false,
          segments: [
            for (final of in RouteDirection.values)
              ButtonSegment(
                value: of,
                enabled: of == direction || viewModel.hasOtherDirection,
                label: Text(
                  viewModel.directionLabel(of),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          selected: {direction},
          onSelectionChanged: (selection) =>
              viewModel.showDirection(selection.single),
        ),
        if (cameras.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              camerasText(cameras.length),
              style: muted.copyWith(fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        if (stops != null)
          SpacingStrip(
            stops: stops,
            lineName: viewModel.lineName,
            colour: viewModel.lineColour,
            buses: viewModel.stripBuses,
            gaps: headways.gaps,
            bunched: headways.bunched,
            onStopTap: viewModel.openStop,
            cameras: cameras,
            onCameraTap: viewModel.openCamera,
          )
        else if (viewModel.stopsLoaded)
          Text('This route’s stops aren’t available.', style: muted)
        else
          Text('Loading stops…', style: muted),
      ],
    );
  }

  /// "6 buses running · 2 bunched · largest gap 16 min": the bunched part
  /// only when any are, the gap part only when one is highlighted.
  static String summaryText(int running, RouteHeadways headways) {
    final largest = headways.largestHighlighted;
    final bunched = headways.bunched.length;
    return [
      running == 1 ? '1 bus running' : '$running buses running',
      if (bunched > 0) '$bunched bunched',
      if (largest != null) 'largest gap ${gapMinutes(largest)} min',
    ].join(' · ');
  }

  /// "7 traffic cameras".
  static String camerasText(int count) =>
      count == 1 ? '1 traffic camera' : '$count traffic cameras';

  @override
  RouteSheetModel viewModelBuilder(BuildContext context) => RouteSheetModel(
    lineId: lineId,
    direction: direction,
    buses: BusPositionsScope.of(context),
  );

  @override
  void onViewModelReady(RouteSheetModel viewModel) => viewModel.onReady();
}
