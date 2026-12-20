import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart';

/// One GPS fix of one vehicle, as captured from a BODS SIRI-VM poll.
class CapturedFix {
  const CapturedFix({
    required this.recordedAt,
    required this.line,
    required this.directionRef,
    required this.position,
  });

  /// The feed's `RecordedAtTime`.
  final DateTime recordedAt;

  final String? line;

  /// The BODS `DirectionRef`, "1" or "2", if the vehicle reported one.
  final String? directionRef;

  final GeoPoint position;
}

/// Each vehicle's distinct fixes, gathered one at a time.
///
/// A fix is identified by its vehicle and recorded time; a later copy of
/// the same fix replaces an earlier one.
class TrackBuilder {
  final _byVehicle = <String, Map<String, CapturedFix>>{};

  /// Adds the fix of [vehicle] recorded at [recordedAt], the feed's text,
  /// which identifies it.
  void add(String vehicle, String recordedAt, CapturedFix fix) =>
      _byVehicle.putIfAbsent(vehicle, () => {})[recordedAt] = fix;

  /// Each vehicle's fixes in time order, keyed by vehicle reference;
  /// vehicles with fewer than [minFixes] fixes are left out, as too few to
  /// score.
  Map<String, List<CapturedFix>> build({int minFixes = 4}) => {
    for (final MapEntry(key: ref, value: fixes) in _byVehicle.entries)
      if (fixes.length >= minFixes)
        ref: fixes.values.toList()
          ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt)),
  };
}

/// Each vehicle's distinct fixes in time order, keyed by vehicle reference,
/// read from the lines of a `polls.jsonl` capture.
///
/// Each line is `{"meta": {...}, "rows": [[ref, line, recorded_at, lat, lon,
/// bearing, dir, dest_ref], ...]}`. Rows without a recorded time or a
/// position are skipped, and vehicles with fewer than [minFixes] fixes are
/// left out.
Map<String, List<CapturedFix>> vehicleTracks(
  Iterable<String> lines, {
  int minFixes = 4,
}) {
  final tracks = TrackBuilder();
  for (final line in lines) {
    if (line.trim().isEmpty) continue;
    final poll = jsonDecode(line) as Map<String, dynamic>;
    for (final row in poll['rows'] as List<dynamic>) {
      final fields = row as List<dynamic>;
      final recorded = fields[2] as String?;
      final lat = fields[3] as String?;
      final lon = fields[4] as String?;
      if (recorded == null || recorded.isEmpty) continue;
      if (lat == null || lat.isEmpty || lon == null || lon.isEmpty) continue;
      tracks.add(
        fields[0] as String,
        recorded,
        CapturedFix(
          recordedAt: DateTime.parse(recorded),
          line: fields[1] as String?,
          directionRef: fields[6] as String?,
          position: GeoPoint(double.parse(lat), double.parse(lon)),
        ),
      );
    }
  }
  return tracks.build(minFixes: minFixes);
}

/// Thrown when an input file can be read but is not what it should be.
class InputFileException implements Exception {
  const InputFileException(this.path, this.reason);

  final String path;
  final String reason;

  @override
  String toString() => '$path: $reason';
}

/// [vehicleTracks] for the capture file at [path].
///
/// Throws an [InputFileException] if it is not a `polls.jsonl` capture.
Map<String, List<CapturedFix>> readVehicleTracks(String path) =>
    parseInputFile(path, () => vehicleTracks(File(path).readAsLinesSync()));

/// The polyline of a TfL Route/Sequence response at [path].
///
/// The first line string is used. It is itself JSON: a list of lines of
/// `[lon, lat]` pairs. Throws an [InputFileException] if the file is not a
/// Route/Sequence response with a usable line.
RouteLine readRouteLine(String path) => parseInputFile(path, () {
  final sequence =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  final lineStrings = sequence['lineStrings'] as List<dynamic>;
  final lines = jsonDecode(lineStrings.first as String) as List<dynamic>;
  return RouteLine([
    for (final pair in lines.first as List<dynamic>)
      GeoPoint(
        ((pair as List<dynamic>)[1] as num).toDouble(),
        (pair[0] as num).toDouble(),
      ),
  ]);
});

/// Runs [parse] on the file at [path], turning a malformed file's error
/// into an [InputFileException]. Errors opening the file pass through.
T parseInputFile<T>(String path, T Function() parse) {
  try {
    return parse();
  } on FormatException catch (e) {
    throw InputFileException(path, 'malformed: ${e.message}');
  } on TypeError catch (e) {
    throw InputFileException(path, 'unexpected structure: $e');
  } on ArgumentError catch (e) {
    throw InputFileException(path, 'unusable: ${e.message}');
  } on StateError catch (e) {
    throw InputFileException(path, 'unusable: ${e.message}');
  }
}

/// The direction a BODS `DirectionRef` names, or null for any other value.
///
/// On route 73 "1" is outbound; the lab assumes the same for whichever line
/// it is given.
RouteDirection? directionFromRef(String? directionRef) =>
    switch (directionRef) {
      '1' => RouteDirection.outbound,
      '2' => RouteDirection.inbound,
      _ => null,
    };
