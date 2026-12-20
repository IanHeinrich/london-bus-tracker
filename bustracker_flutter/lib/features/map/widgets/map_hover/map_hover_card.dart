import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/features/camera/widgets/camera_hover_card/camera_hover_card.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/countdown_eta.dart';
import 'package:bustracker_flutter/ui/common/hover/hovered.dart';
import 'package:bustracker_flutter/ui/common/hover/map_hover.dart';
import 'package:bustracker_flutter/ui/common/hover/stop_peeks.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/stop_letter.dart';
import 'package:flutter/material.dart';

/// What the map knows of a bus for its hover card.
@immutable
class HoverBusInfo {
  const HoverBusInfo({
    required this.lineName,
    this.colour,
    this.destination,
    this.nextStop,
    this.fix,
    required this.ticks,
    this.reconnecting = false,
  });

  final String lineName;

  /// The line's colour on the map, or null for the plain badge.
  final Color? colour;
  final String? destination;

  /// The name of the next stop on its line, when the map has its stops.
  final String? nextStop;

  /// Its latest GPS fix, as the freshness label counts it, or null.
  final ({DateTime recordedAt, AnswerTime answeredAt})? fix;

  /// Ticks once a second for the GPS age.
  final Listenable ticks;
  final bool reconnecting;
}

/// What the map knows of a stop for its hover card: the stop, and its
/// lines' names when the map holds them.
typedef HoverStopInfo = ({BusStop stop, List<String>? lines});

/// The small card by the mouse pointer for the bus, stop or traffic camera
/// it is over on the map ([MapHover.card]): a bus's line, destination, next
/// stop and GPS age; a stop's letter, name, lines and next two arrivals
/// once [MapHover.peeks] has them; a camera's still, name, facing and age
/// ([TrafficCameraHoverCard]).
///
/// It sits beside the pointer, on the other side near an edge of [clear],
/// the part of the map not under the panel or sheet, and takes no pointer
/// events, so clicks and drags reach the map under it. Only it rebuilds
/// when the card changes, and when [changes] says the map's data behind it
/// did; a stop's arrivals count down each second.
class MapHoverCard extends StatelessWidget {
  const MapHoverCard({
    super.key,
    required this.hover,
    required this.busInfo,
    required this.stopInfo,
    this.cameraInfo,
    required this.changes,
    required this.clear,
  });

  final MapHover hover;
  final HoverBusInfo? Function(String plate) busInfo;
  final HoverStopInfo? Function(String naptanId) stopInfo;

  /// The traffic camera the map shows by that id, or null.
  final TrafficCamera? Function(String cameraId)? cameraInfo;

  /// Tells of a change to what [busInfo] and [stopInfo] answer.
  final Listenable changes;

  /// The part of a map of the given size the card stays inside.
  final Rect Function(Size size) clear;

  /// The card's widest.
  static const maxWidth = 260.0;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: ValueListenableBuilder<HoverCardAt?>(
          valueListenable: hover.card,
          builder: (context, card, _) {
            if (card == null) return const SizedBox.shrink();
            return ListenableBuilder(
              listenable: changes,
              builder: (context, _) {
                final Widget? content = switch (card.target) {
                  HoveredBus(:final plate) => switch (busInfo(plate)) {
                    final info? => _BusCard(info: info),
                    null => null,
                  },
                  HoveredStop(:final naptanId) => switch (stopInfo(naptanId)) {
                    final info? => _StopCard(info: info, peeks: hover.peeks),
                    null => null,
                  },
                  HoveredCamera(:final cameraId) => switch (cameraInfo?.call(
                    cameraId,
                  )) {
                    final camera? => TrafficCameraHoverCard(camera: camera),
                    null => null,
                  },
                };
                if (content == null) return const SizedBox.shrink();
                return LayoutBuilder(
                  builder: (context, constraints) => CustomSingleChildLayout(
                    delegate: _BesidePointer(
                      at: card.at,
                      clear: clear(constraints.biggest),
                    ),
                    child: _Frame(child: content),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Places the card below and right of the pointer, flipped to the other
/// side where it would cross [clear]'s edge, and kept inside it.
class _BesidePointer extends SingleChildLayoutDelegate {
  _BesidePointer({required this.at, required this.clear});

  final Offset at;
  final Rect clear;

  /// The gap between the pointer and the card.
  static const gap = 16.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.min(MapHoverCard.maxWidth, constraints.maxWidth),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var x = at.dx + gap;
    if (x + childSize.width > clear.right) x = at.dx - gap - childSize.width;
    var y = at.dy + gap;
    if (y + childSize.height > clear.bottom) {
      y = at.dy - gap - childSize.height;
    }
    x = math.max(clear.left, math.min(x, clear.right - childSize.width));
    y = math.max(clear.top, math.min(y, clear.bottom - childSize.height));
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BesidePointer oldDelegate) =>
      oldDelegate.at != at || oldDelegate.clear != clear;
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.card,
      elevation: 6,
      shadowColor: palette.busMarkers.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: child,
      ),
    );
  }
}

class _BusCard extends StatelessWidget {
  const _BusCard({required this.info});

  final HoverBusInfo info;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 12, color: context.palette.muted);
    final destination = info.destination;
    final nextStop = info.nextStop;
    final fix = info.fix;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LineBadge(info.lineName, colour: info.colour),
            if (destination != null) ...[
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'to $destination',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (nextStop != null) ...[
          const SizedBox(height: 4),
          Text(
            'Next: $nextStop',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted,
          ),
        ],
        if (fix != null) ...[
          const SizedBox(height: 4),
          FreshnessLabel(
            recordedAt: fix.recordedAt,
            answeredAt: fix.answeredAt,
            ticks: info.ticks,
            reconnecting: info.reconnecting,
          ),
        ],
      ],
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({required this.info, required this.peeks});

  final HoverStopInfo info;
  final StopPeeks? peeks;

  /// How many arrivals the card lists.
  static const arrivalCount = 2;

  @override
  Widget build(BuildContext context) {
    final peeks = this.peeks;
    if (peeks == null) return _body(context, null);
    return ValueListenableBuilder<StopPeek?>(
      valueListenable: peeks.peek,
      builder: (context, peek, _) =>
          _body(context, peek?.naptanId == info.stop.naptanId ? peek : null),
    );
  }

  Widget _body(BuildContext context, StopPeek? peek) {
    final palette = context.palette;
    final stop = info.stop;
    final lines = peek?.lines ?? info.lines;
    final times = peek?.times;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StopLetter(stop.stopLetter, size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                stop.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        if (lines != null && lines.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [for (final line in lines) LineBadge(line)],
          ),
        ],
        if (times != null) ...[
          const SizedBox(height: 8),
          if (times.arrivals.arrivals.isEmpty)
            Text(
              'No buses due.',
              style: TextStyle(fontSize: 12, color: palette.muted),
            )
          else
            for (final arrival in times.arrivals.arrivals.take(arrivalCount))
              _ArrivalLine(
                arrival: arrival,
                answeredAt: times.answeredAt,
                ticks: peeks?.ticks,
              ),
        ],
      ],
    );
  }
}

class _ArrivalLine extends StatelessWidget {
  const _ArrivalLine({
    required this.arrival,
    required this.answeredAt,
    required this.ticks,
  });

  final StopArrival arrival;
  final AnswerTime answeredAt;
  final Listenable? ticks;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          LineBadge(arrival.lineName),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'to ${arrival.destination}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          CountdownEta(
            earliest: arrival.earliest,
            expected: arrival.expectedArrival,
            latest: arrival.latest,
            answeredAt: answeredAt,
            ticks: ticks,
            fontSize: 13,
          ),
        ],
      ),
    );
  }
}
