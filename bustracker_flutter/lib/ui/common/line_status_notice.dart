import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_flutter/ui/common/london_time.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// One disruption on one line, from the line status feed: "73 · Diverted:
/// reason" when the reason says the line is diverted, else "73 · Minor
/// Delays: reason" (its severity), or just "73 · Minor Delays" without a
/// reason, on one ellipsised line. Tapping it shows the full reason, and
/// "Until 15 Dec" when the status has an end.
///
/// It carries no TfL name or branding, and the problem amber, not red.
class LineStatusNotice extends StatefulWidget {
  LineStatusNotice(this.disruption) : super(key: keyFor(disruption.lineId));

  /// The key of the notice for line [lineId], whatever its text.
  static Key keyFor(String lineId) =>
      ValueKey('line-status-notice:${lineId.toLowerCase()}');

  final LineDisruption disruption;

  /// The one line: "73 · Diverted: Buses are diverted via …".
  static String headline(LineDisruption disruption) {
    final reason = disruption.reason?.trim() ?? '';
    final status = disruption.diverted ? 'Diverted' : disruption.severity;
    return reason.isEmpty
        ? '${disruption.lineName} · $status'
        : '${disruption.lineName} · $status: $reason';
  }

  /// "Until 15 Dec" for a status that ends at [validTo], on the London
  /// date, else null.
  static String? untilText(DateTime? validTo) {
    if (validTo == null) return null;
    final day = londonTime(validTo);
    return 'Until ${day.day} ${_months[day.month - 1]}';
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  State<LineStatusNotice> createState() => _LineStatusNoticeState();
}

class _LineStatusNoticeState extends State<LineStatusNotice> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = LineStatusNotice.headline(widget.disruption);
    final until = LineStatusNotice.untilText(widget.disruption.validTo);
    final style = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.onSurface,
    );
    return Semantics(
      button: true,
      expanded: _open,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _open = !_open),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: palette.card,
            border: Border.all(color: palette.amber),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: palette.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      maxLines: _open ? null : 1,
                      overflow: _open
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: style,
                    ),
                    if (_open && until != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          until,
                          style: style.copyWith(color: palette.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
