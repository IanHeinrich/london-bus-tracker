import 'package:bustracker_server/src/feeds/non_empty.dart';

import 'line_status_source.dart';

/// The statuses in a `/Line/Mode/bus/Status` response, one per status of
/// each line.
///
/// A line without an id, and a status without severity text, is left out.
/// A period's dates without a zone are read as UTC.
///
/// Throws [FormatException] when the body is not a list.
List<ListedLineStatus> parseLineStatuses(Object? json) {
  if (json is! List) {
    throw const FormatException('Line statuses are not a list');
  }
  return [
    for (final line in json)
      if (line is Map) ..._line(line),
  ];
}

Iterable<ListedLineStatus> _line(Map line) sync* {
  final id = nonEmpty(line['id']);
  final statuses = line['lineStatuses'];
  if (id == null || statuses is! List) return;
  final name = nonEmpty(line['name']) ?? id;
  for (final status in statuses) {
    if (status is! Map) continue;
    final text = nonEmpty(status['statusSeverityDescription']);
    if (text == null) continue;
    final reason = nonEmpty(status['reason']);
    final disruption = status['disruption'];
    final description = disruption is Map
        ? nonEmpty(disruption['description'])
        : null;
    final said = '${reason ?? ''} ${description ?? ''}'.toLowerCase();
    final severity = status['statusSeverity'];
    yield ListedLineStatus(
      lineId: id.toLowerCase(),
      lineName: name,
      severity: severity is int ? severity : null,
      severityText: text,
      reason: reason ?? description,
      diverted: said.contains('divert') || said.contains('diversion'),
      periods: _periods(status['validityPeriods']),
    );
  }
}

List<StatusPeriod> _periods(Object? value) {
  if (value is! List) return const [];
  return [
    for (final period in value)
      if (period is Map)
        StatusPeriod(
          from: _date(period['fromDate']),
          to: _date(period['toDate']),
          isNow: period['isNow'] == true,
        ),
  ];
}

DateTime? _date(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value.trim());
  if (parsed == null) return null;
  return parsed.isUtc
      ? parsed
      : DateTime.utc(
          parsed.year,
          parsed.month,
          parsed.day,
          parsed.hour,
          parsed.minute,
          parsed.second,
          parsed.millisecond,
        );
}
