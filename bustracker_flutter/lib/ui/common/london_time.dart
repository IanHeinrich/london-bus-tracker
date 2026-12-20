/// [instant] on London's wall clock, as a UTC-flagged date: one hour on
/// from UTC between 01:00 UTC on the last Sunday of March and 01:00 UTC on
/// the last Sunday of October (British Summer Time).
DateTime londonTime(DateTime instant) {
  final utc = instant.toUtc();
  final start = _lastSundayAt1(utc.year, DateTime.march);
  final end = _lastSundayAt1(utc.year, DateTime.october);
  final summer = !utc.isBefore(start) && utc.isBefore(end);
  return summer ? utc.add(const Duration(hours: 1)) : utc;
}

/// 01:00 UTC on the last Sunday of [month].
DateTime _lastSundayAt1(int year, int month) {
  final last = DateTime.utc(year, month + 1, 0);
  return DateTime.utc(
    year,
    month,
    last.day - last.weekday % DateTime.daysPerWeek,
    1,
  );
}
