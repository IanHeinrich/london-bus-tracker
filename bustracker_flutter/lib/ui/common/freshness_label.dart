import 'package:bustracker_core/bustracker_core.dart' show FlagThresholds;
import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/ui/common/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// A label's state that rechecks what it shows, [words], on each of
/// [ticks] while [ticking], and rebuilds only when that changes. Its build
/// sets [shown] to what it built.
abstract class TickingWordsState<W extends StatefulWidget, T> extends State<W> {
  Listenable? get ticks;
  bool get ticking => true;

  T words();

  Listenable? _listening;

  /// What the last build showed.
  @protected
  T? shown;

  @override
  void initState() {
    super.initState();
    sync();
  }

  @override
  void didUpdateWidget(W oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    _listening?.removeListener(_tick);
    super.dispose();
  }

  @protected
  void sync() {
    final wanted = ticking ? ticks : null;
    if (identical(wanted, _listening)) return;
    _listening?.removeListener(_tick);
    _listening = wanted?..addListener(_tick);
  }

  void _tick() {
    if (words() != shown) setState(() {});
  }
}

/// How old a bus's GPS fix is.
///
/// The age is rechecked on each of [ticks] (once a second):
/// "GPS 25 s ago" up to [FlagThresholds.staleAfter], then in amber "GPS 3
/// min ago". Without a fix ([recordedAt] null) it reads a muted "No live
/// GPS".
///
/// While [reconnecting] the count stops where it was and the label says so.
class FreshnessLabel extends StatefulWidget {
  const FreshnessLabel({
    super.key,
    required this.recordedAt,
    required this.answeredAt,
    required this.ticks,
    this.reconnecting = false,
    this.fontSize = 12,
  });

  final DateTime? recordedAt;
  final AnswerTime answeredAt;

  /// Ticks once a second, shared by every label.
  final Listenable ticks;
  final bool reconnecting;
  final double fontSize;

  /// The age past which the label turns amber.
  static final staleAfter = const FlagThresholds().staleAfter;

  /// The words for a fix [age] old.
  static String describe(Duration age) {
    if (age <= staleAfter) return 'GPS ${age.inSeconds} s ago';
    return 'GPS ${age.inMinutes} min ago';
  }

  @override
  State<FreshnessLabel> createState() => _FreshnessLabelState();
}

class _FreshnessLabelState extends TickingWordsState<FreshnessLabel, String?> {
  Duration? _frozen;

  @override
  Listenable get ticks => widget.ticks;

  @override
  bool get ticking => widget.recordedAt != null && !widget.reconnecting;

  Duration _age() {
    final recordedAt = widget.recordedAt;
    if (recordedAt == null) return Duration.zero;
    return widget.answeredAt.ageOf(recordedAt);
  }

  @override
  String? words() => widget.recordedAt == null
      ? null
      : FreshnessLabel.describe(_frozen ?? _age());

  /// Holds the age from when reconnecting began.
  @override
  void sync() {
    if (widget.reconnecting) {
      _frozen ??= _age();
    } else {
      _frozen = null;
    }
    super.sync();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final base = TextStyle(fontSize: widget.fontSize, color: palette.muted);
    if (widget.recordedAt == null) {
      shown = null;
      return Text('No live GPS', style: base);
    }
    final age = _frozen ?? _age();
    final text = shown = FreshnessLabel.describe(age);
    final stale = age > FreshnessLabel.staleAfter;
    final style = stale
        ? base.copyWith(color: palette.amber, fontWeight: FontWeight.w600)
        : base;
    if (!widget.reconnecting) return Text(text, style: style);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text, style: style),
          const TextSpan(text: ' · Reconnecting…'),
        ],
      ),
      style: base,
    );
  }
}

/// A plain line under a bus whose GPS fix is older than
/// [FreshnessLabel.staleAfter], saying why the map draws it faded with the
/// crossed-out location pin, which leads the line: "No GPS for 3 min ·
/// position estimated". Nothing while the fix is fresh or there is none.
/// The age is rechecked on each of [ticks].
class StaleGpsNote extends StatefulWidget {
  const StaleGpsNote({
    super.key,
    required this.recordedAt,
    required this.answeredAt,
    required this.ticks,
  });

  final DateTime? recordedAt;
  final AnswerTime answeredAt;

  /// Ticks once a second, shared by every label.
  final Listenable ticks;

  /// The words for a fix [age] old, or null while it is fresh.
  static String? describe(Duration age) {
    if (age <= FreshnessLabel.staleAfter) return null;
    return 'No GPS for ${age.inMinutes} min · position estimated';
  }

  @override
  State<StaleGpsNote> createState() => _StaleGpsNoteState();
}

class _StaleGpsNoteState extends TickingWordsState<StaleGpsNote, String?> {
  @override
  Listenable get ticks => widget.ticks;

  @override
  bool get ticking => widget.recordedAt != null;

  @override
  String? words() {
    final recordedAt = widget.recordedAt;
    if (recordedAt == null) return null;
    return StaleGpsNote.describe(widget.answeredAt.ageOf(recordedAt));
  }

  @override
  Widget build(BuildContext context) {
    final text = shown = words();
    if (text == null) return const SizedBox.shrink();
    final muted = context.palette.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_off, size: 13, color: muted),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text, style: TextStyle(fontSize: 12, color: muted)),
        ),
      ],
    );
  }
}
