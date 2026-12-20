import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/countdown_eta.dart';
import 'package:bustracker_flutter/ui/common/distance_text.dart';
import 'package:bustracker_flutter/ui/common/line_badge.dart';
import 'package:bustracker_flutter/ui/common/stop_letter.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A stop's next buses as answered, for its row to count down.
@immutable
class StopRowTimes {
  const StopRowTimes({
    required this.arrivals,
    required this.answeredAt,
    required this.ticks,
    required this.holdAfter,
  });

  /// The buses due soonest, soonest first.
  final List<StopArrival> arrivals;

  final AnswerTime answeredAt;

  /// Ticks once a second while the times count down, or null when they
  /// hold still.
  final Listenable? ticks;

  /// How old an answer counts down to: the feed's interval and 30 s more,
  /// about as fresh as the server's own cache keeps it.
  final Duration holdAfter;
}

/// A stop in Nearby or "Your stops": its letter, name and where it goes,
/// with its distance when known and the badges of [lineNames]; under them
/// the next buses when [times] are held.
class NearbyStopRow extends StatelessWidget {
  const NearbyStopRow({
    super.key,
    required this.stop,
    required this.onTap,
    this.metres,
    this.lineNames = const [],
    this.times,
  });

  final BusStop stop;
  final double? metres;
  final List<String> lineNames;
  final StopRowTimes? times;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final towards = stop.towards;
    final metres = this.metres;
    final details = [
      if (towards != null && towards.isNotEmpty) 'towards $towards',
      if (metres != null) stopDistanceText(metres),
    ].join(' · ');
    final times = this.times;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StopLetter(stop.stopLetter),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stop.name,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: TextStyle(fontSize: 12, color: palette.muted),
                    ),
                  if (lineNames.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final name in lineNames) LineBadge(name),
                        ],
                      ),
                    ),
                  if (times != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: _NextBuses(times),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: palette.muted),
          ],
        ),
      ),
    );
  }
}

/// A stop's next buses, each its line's badge and when it is due, counting
/// down between answers ([CountdownEta]).
class _NextBuses extends StatelessWidget {
  const _NextBuses(this.times);

  final StopRowTimes times;

  @override
  Widget build(BuildContext context) {
    final arrivals = times.arrivals;
    if (arrivals.isEmpty) {
      return Text(
        'No buses due',
        style: TextStyle(fontSize: 12, color: context.palette.muted),
      );
    }
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final (i, arrival) in arrivals.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LineBadge(arrival.lineName),
              const SizedBox(width: 6),
              CountdownEta(
                earliest: arrival.earliest,
                expected: arrival.expectedArrival,
                latest: arrival.latest,
                answeredAt: times.answeredAt,
                ticks: times.ticks,
                holdAfter: times.holdAfter,
                highlight: i == 0,
                fontSize: 13,
              ),
            ],
          ),
      ],
    );
  }
}
