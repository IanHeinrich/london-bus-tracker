import 'package:bustracker_flutter/services/answer_time.dart';
import 'package:bustracker_flutter/services/arrivals_service.dart';
import 'package:bustracker_flutter/ui/common/eta_text.dart';
import 'package:bustracker_flutter/ui/common/freshness_label.dart';
import 'package:flutter/material.dart';

/// When a bus is due, from its [earliest], [expected] and [latest], as
/// [etaText] words it, counted down between answers from [answeredAt].
/// Rechecked on each of [ticks], once a second, and rebuilt only when the
/// words change; held still while [ticks] is null.
///
/// An answer older than [holdAfter], as while the polls keep failing,
/// counts no further: the time holds where it got to.
///
/// In the accent when [highlight], or when due now unless it got there
/// only by holding an old answer. The text itself carries [textKey].
class CountdownEta extends StatefulWidget {
  const CountdownEta({
    super.key,
    required this.earliest,
    required this.expected,
    required this.latest,
    required this.answeredAt,
    required this.ticks,
    this.highlight = false,
    this.fontSize = 20,
    this.fontWeight = FontWeight.w700,
    this.textKey,
    this.holdAfter,
  });

  final DateTime earliest;
  final DateTime expected;
  final DateTime latest;
  final AnswerTime answeredAt;
  final Listenable? ticks;
  final bool highlight;
  final double fontSize;
  final FontWeight fontWeight;
  final Key? textKey;

  /// How old an answer counts down to; [defaultHoldAfter] when null.
  final Duration? holdAfter;

  /// Two polls missed.
  static final defaultHoldAfter = ArrivalsService.pollInterval * 2;

  @override
  State<CountdownEta> createState() => _CountdownEtaState();
}

class _CountdownEtaState extends TickingWordsState<CountdownEta, String> {
  @override
  Listenable? get ticks => widget.ticks;

  @override
  String words() => _words(_elapsed());

  Duration get _holdAfter => widget.holdAfter ?? CountdownEta.defaultHoldAfter;

  /// The time since the answer, up to [CountdownEta.holdAfter].
  Duration _elapsed() {
    final elapsed = widget.answeredAt.sinceArrival;
    return elapsed > _holdAfter ? _holdAfter : elapsed;
  }

  String _words(Duration elapsed) => etaText(
    earliest: widget.earliest,
    expected: widget.expected,
    latest: widget.latest,
    now: widget.answeredAt.serverTime.add(elapsed),
  );

  @override
  Widget build(BuildContext context) {
    final elapsed = _elapsed();
    final words = shown = _words(elapsed);
    final due =
        words == dueText &&
        (elapsed < _holdAfter || _words(Duration.zero) == dueText);
    return Text(
      words,
      key: widget.textKey,
      style: TextStyle(
        fontSize: widget.fontSize,
        fontWeight: widget.fontWeight,
        color: widget.highlight || due
            ? Theme.of(context).colorScheme.primary
            : null,
      ),
    );
  }
}
