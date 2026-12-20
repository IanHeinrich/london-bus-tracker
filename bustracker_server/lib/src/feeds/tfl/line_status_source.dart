/// A span of time a line status applies for, as TfL gives it.
class StatusPeriod {
  const StatusPeriod({this.from, this.to, this.isNow = false});

  final DateTime? from;

  final DateTime? to;

  /// TfL's own word, when it answered, that the period includes that
  /// moment.
  final bool isNow;

  /// Whether the period is in force at [now]: never once [to] has passed;
  /// otherwise when TfL said so ([isNow]) or [now] is within the bounds it
  /// gives.
  bool covers(DateTime now) {
    if (to != null && !now.isBefore(to!)) return false;
    return isNow ||
        ((from == null || !now.isBefore(from!)) &&
            (from != null || to != null));
  }
}

/// One status of one bus line as TfL's status list gives it.
class ListedLineStatus {
  const ListedLineStatus({
    required this.lineId,
    required this.lineName,
    required this.severityText,
    required this.diverted,
    this.severity,
    this.reason,
    this.periods = const [],
  });

  /// The network line id, e.g. `73` or `n73`, in lower case.
  final String lineId;

  /// The line's name as TfL shows it, e.g. `N73`.
  final String lineName;

  /// TfL's severity code; 10 is Good Service. Null when TfL gives none.
  final int? severity;

  /// TfL's severity text, e.g. `Special Service`.
  final String severityText;

  /// TfL's explanation, untrimmed, when it gives one.
  final String? reason;

  /// Whether the reason or the disruption's description speaks of a
  /// diversion.
  final bool diverted;

  /// The validity periods; empty when TfL gives none, which means the
  /// status is in force without end.
  final List<StatusPeriod> periods;

  /// Whether this status is Good Service.
  bool get isGood => severity == goodServiceSeverity;

  /// Whether the status is in force at [now]: no validity period at all, or
  /// one that covers [now].
  bool inForceAt(DateTime now) =>
      periods.isEmpty || periods.any((p) => p.covers(now));
}

/// TfL's severity code for Good Service.
const int goodServiceSeverity = 10;

/// The statuses of TfL's bus lines.
abstract interface class LineStatusSource {
  /// Every status of every bus line, Good Service ones included.
  ///
  /// Throws when the list cannot be read.
  Future<List<ListedLineStatus>> busStatuses();
}
