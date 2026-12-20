import 'dart:math' as math;

/// The most doublings [backoff] applies: 2^20 times any interval is past
/// any sensible maximum, and capping the exponent keeps the product from
/// overflowing after a long outage.
const _maxDoublings = 20;

/// The first multiple of [interval] since the epoch after [time], or at it
/// when [inclusive]. Slots fixed to the clock mean a restart never polls
/// sooner than the schedule would have.
DateTime slotFrom(
  DateTime time,
  Duration interval, {
  required bool inclusive,
}) {
  final step = interval.inMicroseconds;
  final at = time.microsecondsSinceEpoch;
  var slot = at ~/ step * step;
  if (slot < at || !inclusive) slot += step;
  return DateTime.fromMicrosecondsSinceEpoch(slot, isUtc: true);
}

DateTime earliest(DateTime a, DateTime b) => a.isBefore(b) ? a : b;

/// The wait after [failures] failures in a row: [interval] doubled per
/// failure, at most [max].
Duration backoff(Duration interval, int failures, Duration max) {
  final factor = math.pow(2, math.min(failures, _maxDoublings)).toInt();
  final wait = interval * factor;
  return wait > max ? max : wait;
}

/// The slot after [slot], or [now] if the capture has fallen behind.
DateTime following(DateTime slot, Duration interval, DateTime now) {
  final next = slot.add(interval);
  return next.isBefore(now) ? now : next;
}

/// [d] in its largest whole unit, such as `7d`, `5m` or `90s`.
String compactDuration(Duration d) => switch (d.inSeconds) {
  final s when s > 0 && s % Duration.secondsPerDay == 0 => '${d.inDays}d',
  final s when s > 0 && s % Duration.secondsPerHour == 0 => '${d.inHours}h',
  final s when s % Duration.secondsPerMinute == 0 => '${d.inMinutes}m',
  final s => '${s}s',
};
