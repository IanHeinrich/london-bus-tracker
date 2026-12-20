import 'package:bustracker_lab/src/util/time.dart';

/// The directions each line's route sequence is asked for, in the order a
/// route snapshot asks for them.
const routeDirections = ['inbound', 'outbound'];

/// The line ids in a decoded TfL `/Line/Mode/bus` body [json], in TfL's
/// order without repeats, and how many entries were left out for having no
/// `id`.
///
/// Throws [FormatException] when the body is not a list or names no line,
/// so an empty answer never replaces a list that worked.
(List<String>, int) busLineIds(Object? json) {
  if (json is! List) throw const FormatException('bus lines is not a list');
  final ids = <String>{};
  var skipped = 0;
  for (final entry in json) {
    final id = entry is Map ? entry['id'] : null;
    if (id is String && id.trim().isNotEmpty) {
      ids.add(id.trim());
    } else {
      skipped++;
    }
  }
  if (ids.isEmpty) throw const FormatException('no bus lines');
  return (ids.toList(), skipped);
}

/// The record of a decoded TfL `/Line/{id}/Route/Sequence/{direction}` body
/// [json] for [line] and [direction]: the whole body, as TfL sent it.
///
/// Throws [FormatException] when the body is not a JSON object.
Map<String, Object> routeSequenceRecord(
  Object? json, {
  required String line,
  required String direction,
  required DateTime polledAt,
}) {
  if (json is! Map) {
    throw const FormatException('route sequence is not an object');
  }
  return {
    'poll': isoUtc(polledAt),
    'line': line,
    'direction': direction,
    'body': json,
  };
}
