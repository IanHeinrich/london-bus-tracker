/// What [etaText] says of a bus under a minute away.
const dueText = 'Due';

/// When a bus is due, from [now]: "Due" under a minute away, one number
/// when its range is narrower than a minute, otherwise the range in whole
/// minutes ("4–6 min").
String etaText({
  required DateTime earliest,
  required DateTime expected,
  required DateTime latest,
  required DateTime now,
}) {
  if (expected.difference(now) < const Duration(minutes: 1)) return dueText;
  int minutes(DateTime at) => (at.difference(now).inSeconds / 60).round();
  if (latest.difference(earliest) < const Duration(minutes: 1)) {
    return '${minutes(expected)} min';
  }
  var from = minutes(earliest);
  if (from < 1) from = 1;
  var to = minutes(latest);
  if (to < from) to = from;
  return from == to ? '$from min' : '$from–$to min';
}
