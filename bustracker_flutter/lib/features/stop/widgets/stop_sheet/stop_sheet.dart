import 'package:bustracker_client/bustracker_client.dart' show StopArrival;
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/features/stop/widgets/arrival_row/arrival_row.dart';
import 'package:bustracker_flutter/features/stop/widgets/stop_sheet/stop_sheet_model.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/favourite_star.dart';
import 'package:bustracker_flutter/ui/common/line_status_notice.dart';
import 'package:bustracker_flutter/ui/common/section_heading.dart';
import 'package:bustracker_flutter/ui/common/sheet/sheet_close_button.dart';
import 'package:bustracker_flutter/ui/common/stop_letter.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// A stop: its name, letter and direction with a star, chips to filter by
/// line, a notice for each line shown that is disrupted, and the buses due
/// soonest first. With a mouse, the bus of the row under the pointer is
/// highlighted on the map.
class StopSheet extends StackedView<StopSheetModel> {
  const StopSheet({super.key, required this.naptanId});

  final String naptanId;

  @override
  Widget builder(
    BuildContext context,
    StopSheetModel viewModel,
    Widget? child,
  ) {
    final stop = viewModel.detail?.stop;
    final towards = stop?.towards;
    final walk = viewModel.walkMinutes;
    final details = [
      if (towards != null && towards.isNotEmpty) 'towards $towards',
      if (walk != null) '$walk min walk',
    ].join(' · ');
    final lines = viewModel.lines;
    return MapSheet(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stop != null)
              Padding(
                padding: const EdgeInsets.only(right: 10, top: 2),
                child: StopLetter(stop.stopLetter),
              ),
            Expanded(
              child: MapSheetHeader(
                title:
                    stop?.name ??
                    (viewModel.isUnknown ? 'Unknown stop' : 'Bus stop'),
                subtitle: details.isEmpty ? null : details,
                onTitleTap: viewModel.showOnMap,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (stop != null)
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
            ),
          ],
        ),
        if (lines.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: viewModel.lineFilter == null,
                  onSelected: (_) => viewModel.filterBy(null),
                ),
                for (final line in lines)
                  ChoiceChip(
                    key: ValueKey('line-filter:${line.lineId}'),
                    avatar: _LineDot(viewModel.colourOf(line.lineId)),
                    label: Text(line.name),
                    selected: viewModel.lineFilter == line.lineId,
                    onSelected: (selected) =>
                        viewModel.filterBy(selected ? line.lineId : null),
                  ),
              ],
            ),
          ),
        for (final disruption in viewModel.disruptions)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LineStatusNotice(disruption),
          ),
        const SizedBox(height: 8),
        ..._arrivals(context, viewModel),
      ],
    );
  }

  /// The arrivals section's heading.
  static const arrivingHere = 'Arriving here';

  List<Widget> _arrivals(BuildContext context, StopSheetModel viewModel) {
    final muted = TextStyle(color: context.palette.muted);
    const heading = Padding(
      padding: EdgeInsets.only(bottom: 4),
      child: SectionHeading(arrivingHere),
    );
    if (viewModel.arrivalsUnavailable) {
      return [
        heading,
        Text('Arrival times aren’t available right now.', style: muted),
      ];
    }
    final answeredAt = viewModel.answeredAt;
    if (answeredAt == null) {
      return [heading, Text('Loading arrivals…', style: muted)];
    }
    final arrivals = viewModel.arrivals;
    if (arrivals.isEmpty) {
      return [
        heading,
        Text(
          viewModel.lineFilter == null
              ? 'No buses due.'
              : 'No buses on this route due.',
          style: muted,
        ),
      ];
    }
    return [
      heading,
      for (final (i, arrival) in arrivals.indexed)
        _linked(arrival, _row(viewModel, arrival, i == 0, answeredAt)),
    ];
  }

  /// [arrival]'s row, linking a stuck bus to the camera by it.
  static ArrivalRow _row(
    StopSheetModel viewModel,
    StopArrival arrival,
    bool soonest,
    AnswerTime answeredAt,
  ) {
    final cameraId = viewModel.stuckCameraOf(arrival);
    return ArrivalRow(
      key: ArrivalRow.keyFor(arrival),
      arrival: arrival,
      soonest: soonest,
      lineColour: viewModel.colourOf(arrival.lineId),
      answeredAt: answeredAt,
      ticks: viewModel.seconds,
      reconnecting: viewModel.isReconnecting,
      note: viewModel.noteOf(arrival),
      onSeeCamera: cameraId == null
          ? null
          : () => viewModel.openCamera(arrival, cameraId),
      onTap: () => viewModel.openBus(arrival),
      onLineTap: () => viewModel.openRoute(arrival),
    );
  }

  /// [row], highlighting [arrival]'s bus on the map while a mouse pointer
  /// is over it, when the bus has a live position.
  static Widget _linked(StopArrival arrival, Widget row) => HoverLink(
    key: ValueKey('arrival-hover:${arrival.plate}:${arrival.tripId}'),
    target: switch (arrival.vehicle) {
      final vehicle? => HoveredBus(vehicle.plate),
      null => null,
    },
    child: row,
  );

  @override
  StopSheetModel viewModelBuilder(BuildContext context) =>
      StopSheetModel(naptanId: naptanId);

  @override
  void onViewModelReady(StopSheetModel viewModel) => viewModel.onReady();
}

/// A line's colour on its filter chip.
class _LineDot extends StatelessWidget {
  const _LineDot(this.colour);

  final Color? colour;

  @override
  Widget build(BuildContext context) => Container(
    width: 12,
    height: 12,
    decoration: BoxDecoration(
      color: colour ?? context.palette.busMarkers.badge,
      shape: BoxShape.circle,
    ),
  );
}
