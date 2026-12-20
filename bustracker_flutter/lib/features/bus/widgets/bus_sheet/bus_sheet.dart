import 'package:bustracker_flutter/features/bus/widgets/bus_sheet/bus_sheet_model.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_ahead/camera_ahead_row.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/hover/hover_region.dart';
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/sheet/map_sheet.dart';
import 'package:bustracker_flutter/ui/common/countdown_eta.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:bustracker_flutter/ui/common/ends_early_tag.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/section_heading.dart';
import 'package:bustracker_flutter/ui/common/sheet/sheet_close_button.dart';
import 'package:bustracker_flutter/ui/common/stuck_text.dart';
import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';

/// One bus: its line and destination, plate and GPS freshness (with a line
/// saying its position is estimated once the fix is stale), "Stuck for 4
/// min near Angel Station" while the server flags it stuck, whether its trip
/// ends early, when it is due at the rider's stop, the stops ahead,
/// the next bus on its line, and, above the stops, a traffic camera ahead
/// on its route when one is working ([CameraAheadRow]). Its line's badge is
/// in the colour the map draws the line in, and the soonest times are in
/// the accent. While the bus is stuck its camera card is the expanded one
/// ([CameraAheadRow.stuck]). With a mouse, the stop ahead under the pointer is
/// highlighted on the map.
class BusSheet extends StackedView<BusSheetModel> {
  const BusSheet({super.key, required this.plate, this.fromStop});

  final String plate;
  final String? fromStop;

  static Key callKey(String naptanId) => ValueKey('call:$naptanId');
  static const toYourStopKey = ValueKey('to-your-stop');
  static const stuckKey = ValueKey('stuck-for');

  @override
  Widget builder(BuildContext context, BusSheetModel viewModel, Widget? child) {
    final endsAt = viewModel.endsAt;
    final toYourStop = viewModel.toYourStop;
    final next = viewModel.nextBus;
    final lineName = viewModel.lineName;
    final along = viewModel.alongRoute;
    return MapSheet(
      children: [
        _BusHeader(viewModel),
        if (endsAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: EndsEarlyTag(endsAt),
            ),
          ),
        if (toYourStop != null) _ToYourStop(viewModel, toYourStop),
        if (next != null && lineName != null)
          _NextBusButton(
            text: 'Next $lineName · ${next.minutesBehind} min behind',
            onPressed: viewModel.openNext,
          ),
        if (along != null)
          ListenableBuilder(
            // Keyed so the row keeps its state as the rows above it come
            // and go.
            key: ValueKey(
              'camera-ahead:${along.lineId}:${along.direction.name}',
            ),
            // The drawn bus moves on between messages.
            listenable: viewModel.seconds,
            builder: (context, _) {
              final now = viewModel.alongRoute ?? along;
              return CameraAheadRow(
                lineId: now.lineId,
                direction: now.direction,
                s: now.s,
                stuck: viewModel.stuckFor != null,
                onOpen: viewModel.openCamera,
              );
            },
          ),
        const SizedBox(height: 16),
        ..._calls(context, viewModel),
      ],
    );
  }

  List<Widget> _calls(BuildContext context, BusSheetModel viewModel) {
    final muted = TextStyle(color: context.palette.muted);
    if (viewModel.unavailable) {
      return [
        Text('This bus’s times aren’t available right now.', style: muted),
      ];
    }
    final answeredAt = viewModel.answeredAt;
    if (answeredAt == null) {
      return [Text('Loading…', style: muted)];
    }
    if (viewModel.calls.isEmpty) {
      return [Text('No stops ahead are predicted.', style: muted)];
    }
    return [
      const SectionHeading('Stops ahead'),
      const SizedBox(height: 4),
      for (final (i, call) in viewModel.calls.indexed)
        HoverLink(
          key: callKey(call.naptanId),
          target: HoveredStop(call.naptanId),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    call.stopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: call.naptanId == fromStop
                          ? FontWeight.w700
                          : FontWeight.w400,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                CountdownEta(
                  earliest: call.earliest,
                  expected: call.expectedArrival,
                  latest: call.latest,
                  answeredAt: answeredAt,
                  ticks: viewModel.seconds,
                  highlight: i == 0,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ],
            ),
          ),
        ),
    ];
  }

  @override
  BusSheetModel viewModelBuilder(BuildContext context) => BusSheetModel(
    plate: plate,
    fromStop: fromStop,
    buses: BusPositionsScope.of(context),
  );

  @override
  void onViewModelReady(BusSheetModel viewModel) => viewModel.onReady();
}

/// The bus's line, destination, plate and freshness, and how long it has
/// been stuck, with the sheet's close button.
class _BusHeader extends StatelessWidget {
  const _BusHeader(this.viewModel);

  final BusSheetModel viewModel;

  /// "Stuck for 4 min near Angel Station", without "near …" while the next
  /// stop is not known.
  String _stuckLine(Duration stuckFor) {
    final text = stuckForText(stuckFor);
    final next = viewModel.nextStopName;
    return next == null ? text : '$text near $next';
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 12, color: context.palette.muted);
    final fix = viewModel.fix;
    final lineName = viewModel.lineName;
    final destination = viewModel.destination;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lineName != null)
          Padding(
            padding: const EdgeInsets.only(right: 10, top: 2),
            child: LineBadge(lineName, colour: viewModel.lineColour),
          ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MapSheetHeader(
                title: destination == null ? 'Bus' : 'to $destination',
                onTitleTap: viewModel.showOnMap,
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Bus ${viewModel.plate}', style: muted),
                  if (fix != null) ...[
                    Text('·', style: muted),
                    FreshnessLabel(
                      recordedAt: fix.recordedAt,
                      answeredAt: fix.answeredAt,
                      ticks: viewModel.seconds,
                      reconnecting: viewModel.isReconnecting,
                    ),
                  ],
                ],
              ),
              if (fix != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: StaleGpsNote(
                    recordedAt: fix.recordedAt,
                    answeredAt: fix.answeredAt,
                    ticks: viewModel.seconds,
                  ),
                ),
              // Rechecked each second: a fix going stale ends it.
              ListenableBuilder(
                listenable: viewModel.seconds,
                builder: (context, _) {
                  final stuckFor = viewModel.stuckFor;
                  if (stuckFor == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      _stuckLine(stuckFor),
                      key: BusSheet.stuckKey,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        SheetCloseButton(onClose: viewModel.close, onBack: viewModel.back),
      ],
    );
  }
}

/// When the bus is due at the rider's stop.
class _ToYourStop extends StatelessWidget {
  const _ToYourStop(this.viewModel, this.due);

  final BusSheetModel viewModel;
  final ({BusEta eta, AnswerTime answeredAt}) due;

  @override
  Widget build(BuildContext context) {
    final stopName = viewModel.fromStopName;
    return Container(
      key: BusSheet.toYourStopKey,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.palette.accentSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              stopName == null ? 'To your stop' : 'To your stop · $stopName',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          CountdownEta(
            earliest: due.eta.earliest,
            expected: due.eta.expected,
            latest: due.eta.latest,
            answeredAt: due.answeredAt,
            ticks: viewModel.seconds,
            highlight: true,
          ),
        ],
      ),
    );
  }
}

class _NextBusButton extends StatelessWidget {
  const _NextBusButton({required this.text, required this.onPressed});

  final String text;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton(onPressed: onPressed, child: Text(text)),
    ),
  );
}
