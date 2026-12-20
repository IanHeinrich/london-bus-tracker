import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/countdown_eta.dart';
import 'package:bustracker_flutter/features/stop/widgets/mini_route_strip/mini_route_strip.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/ends_early_tag.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/stuck_text.dart';
import 'package:flutter/material.dart';

/// One bus due at a stop: its line's badge on the left; then, as the
/// row's title, how many stops away it is with the mini route strip; under
/// that, muted, "to" its destination with the ends-early tag when its trip
/// ends early; and last, muted, how fresh its GPS is. When it is due here
/// is on the right, the row's most prominent text, counting down between
/// answers ([CountdownEta]). Without a stop count (no live position) the
/// destination is the title instead, not repeated below. Tapping the row
/// calls [onTap]; tapping the line's badge calls [onLineTap].
///
/// A bus flagged stuck says under its freshness "Not moving for 4 min",
/// ticking, with "· see camera" when [onSeeCamera] is given, which tapping
/// calls. The spacing [note] on the line's arrivals after this one, such as
/// "16 min gap after this one", comes last, in amber.
///
/// The time is in the accent when the bus is [soonest] or due now; the
/// badge is in [lineColour], the line's colour on the map, when given.
class ArrivalRow extends StatelessWidget {
  const ArrivalRow({
    super.key,
    required this.arrival,
    required this.answeredAt,
    required this.ticks,
    required this.reconnecting,
    required this.onTap,
    required this.onLineTap,
    this.soonest = false,
    this.lineColour,
    this.note,
    this.onSeeCamera,
  });

  final StopArrival arrival;

  /// The time on the answer [arrival] came in.
  final AnswerTime answeredAt;

  /// Ticks once a second for the freshness label and the time.
  final Listenable ticks;

  /// Whether the live stream is reconnecting, which holds the freshness.
  final bool reconnecting;
  final VoidCallback onTap;
  final VoidCallback onLineTap;

  /// Whether this is the first bus due among those shown.
  final bool soonest;
  final Color? lineColour;

  /// The wait after this bus on its line, or null.
  final String? note;

  /// Opens the traffic camera by the stuck bus, or null for none.
  final VoidCallback? onSeeCamera;

  /// The key of the time text in the row for [arrival].
  static Key etaKeyFor(StopArrival arrival) =>
      ValueKey('arrival-eta:${arrival.plate}:${arrival.tripId}');

  static Key keyFor(StopArrival arrival) =>
      ValueKey('arrival:${arrival.plate}:${arrival.tripId}');

  /// The key of the "Not moving" line in the row for [arrival].
  static Key stuckKeyFor(StopArrival arrival) =>
      ValueKey('arrival-stuck:${arrival.plate}:${arrival.tripId}');

  /// The key of the spacing note in the row for [arrival].
  static Key noteKeyFor(StopArrival arrival) =>
      ValueKey('arrival-note:${arrival.plate}:${arrival.tripId}');

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final vehicle = arrival.vehicle;
    final endsAt = vehicle?.endsAt;
    final note = this.note;
    final stopsAway = arrival.stopsAway;
    const title = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    Widget destinationLine(TextStyle style) => Row(
      children: [
        Flexible(
          child: Text(
            'to ${arrival.destination}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (endsAt != null) ...[
          const SizedBox(width: 6),
          Flexible(child: EndsEarlyTag(endsAt)),
        ],
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _LineButton(
              name: arrival.lineName,
              colour: lineColour,
              onTap: onLineTap,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stopsAway != null)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Text(MiniRouteStrip.describe(stopsAway), style: title),
                        MiniRouteStrip(stopsAway: stopsAway),
                      ],
                    )
                  else
                    destinationLine(title),
                  if (stopsAway != null) ...[
                    const SizedBox(height: 2),
                    destinationLine(
                      TextStyle(fontSize: 13, color: palette.muted),
                    ),
                  ],
                  const SizedBox(height: 4),
                  FreshnessLabel(
                    recordedAt: vehicle?.recordedAt,
                    answeredAt: answeredAt,
                    ticks: ticks,
                    reconnecting: reconnecting,
                  ),
                  if (vehicle?.stuckSince case final stuckSince?)
                    _NotMoving(
                      key: stuckKeyFor(arrival),
                      stuckSince: stuckSince,
                      recordedAt: vehicle!.recordedAt,
                      answeredAt: answeredAt,
                      ticks: ticks,
                      onSeeCamera: onSeeCamera,
                    ),
                  if (note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      note,
                      key: noteKeyFor(arrival),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: palette.amber,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            CountdownEta(
              earliest: arrival.earliest,
              expected: arrival.expectedArrival,
              latest: arrival.latest,
              answeredAt: answeredAt,
              ticks: ticks,
              highlight: soonest,
              textKey: etaKeyFor(arrival),
            ),
          ],
        ),
      ),
    );
  }
}

/// The line's badge at the start of a row, which opens the line.
class _LineButton extends StatelessWidget {
  const _LineButton({
    required this.name,
    required this.colour,
    required this.onTap,
  });

  final String name;
  final Color? colour;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Route $name',
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // A full tap target, the badge at its top left.
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: kMinInteractiveDimension,
          minHeight: kMinInteractiveDimension,
        ),
        child: Align(
          alignment: Alignment.topLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: LineBadge(name, colour: colour),
          ),
        ),
      ),
    ),
  );
}

/// "Not moving for 4 min" under a stuck bus's freshness, rechecked on each
/// of [ticks], with "· see camera" when [onSeeCamera] is given: then the
/// whole line is a link to the camera. Nothing once the fix from
/// [recordedAt] is older than [FreshnessLabel.staleAfter]: a bus with no
/// fresh position is not known to be still.
class _NotMoving extends StatefulWidget {
  const _NotMoving({
    super.key,
    required this.stuckSince,
    required this.recordedAt,
    required this.answeredAt,
    required this.ticks,
    required this.onSeeCamera,
  });

  final DateTime stuckSince;
  final DateTime recordedAt;
  final AnswerTime answeredAt;
  final Listenable ticks;
  final VoidCallback? onSeeCamera;

  @override
  State<_NotMoving> createState() => _NotMovingState();
}

class _NotMovingState extends TickingWordsState<_NotMoving, String?> {
  @override
  Listenable get ticks => widget.ticks;

  @override
  String? words() {
    final answeredAt = widget.answeredAt;
    if (answeredAt.ageOf(widget.recordedAt) > FreshnessLabel.staleAfter) {
      return null;
    }
    return notMovingText(answeredAt.ageOf(widget.stuckSince));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = shown = words();
    if (text == null) return const SizedBox.shrink();
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: palette.amber,
    );
    final onSeeCamera = widget.onSeeCamera;
    if (onSeeCamera == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text(text, style: style),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Semantics(
        link: true,
        child: InkWell(
          onTap: onSeeCamera,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text),
                  TextSpan(
                    text: ' · see camera',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
