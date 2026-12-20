import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/tracks.dart';
import 'package:bustracker_lab/src/capture/hourly_files.dart';

/// The capture fix files at [path]: the one file, or every
/// `fixes-*.ndjson.gz` file in a directory, the hour still being written
/// (`.part`) included, in name order.
List<File> captureFixFiles(String path) {
  if (!FileSystemEntity.isDirectorySync(path)) return [File(path)];
  return Directory(path).listSync().whereType<File>().where((f) {
    final name = f.uri.pathSegments.last;
    return name.startsWith('fixes-') &&
        (name.endsWith('.ndjson.gz') || name.endsWith('.ndjson.gz$partSuffix'));
  }).toList()..sort((a, b) => a.path.compareTo(b.path));
}

/// Each vehicle's fixes from the capture fixes at [path], a file or a
/// directory of hourly files as [captureFixFiles] finds them, read a file
/// at a time.
///
/// With [line], only the vehicles whose last fix reports it are kept, all
/// their fixes with them: the vehicles the along-line scoring picks, so a
/// day of all London need not fit in memory to score one route, and the
/// route scores exactly as from a `polls.jsonl` capture. That takes two
/// reads, the first finding each vehicle's last line.
///
/// Fixes are kept as [vehicleTracks] keeps `polls.jsonl` rows. Throws an
/// [InputFileException] if they are not capture fixes.
Map<String, List<CapturedFix>> readCaptureTracks(String path, {String? line}) {
  final files = captureFixFiles(path);
  Set<String>? wanted;
  if (line != null) {
    final last = <String, (DateTime, String?)>{};
    _forEachFix(files, (vehicle, _, fix) {
      final seen = last[vehicle];
      // An equal time is a later copy of the same fix, which replaces it.
      if (seen == null || !fix.recordedAt.isBefore(seen.$1)) {
        last[vehicle] = (fix.recordedAt, fix.line);
      }
    });
    wanted = {
      for (final MapEntry(key: vehicle, value: (_, lastLine)) in last.entries)
        if (lastLine == line) vehicle,
    };
  }
  final tracks = TrackBuilder();
  _forEachFix(files, (vehicle, recorded, fix) {
    if (wanted == null || wanted.contains(vehicle)) {
      tracks.add(vehicle, recorded, fix);
    }
  });
  return tracks.build();
}

/// Calls [onFix] with the vehicle, the recorded time as written, and the
/// fix, for every fix in [files].
void _forEachFix(
  List<File> files,
  void Function(String vehicle, String recorded, CapturedFix fix) onFix,
) {
  for (final file in files) {
    parseInputFile(file.path, () {
      forEachCaptureLine(file, (text) {
        if (text.trim().isEmpty) return;
        final fix = jsonDecode(text) as Map<String, dynamic>;
        final recorded = fix['recordedAt'] as String;
        onFix(
          fix['vehicle'] as String,
          recorded,
          CapturedFix(
            recordedAt: DateTime.parse(recorded),
            line: fix['line'] as String?,
            directionRef: fix['direction'] as String?,
            position: GeoPoint(
              (fix['lat'] as num).toDouble(),
              (fix['lon'] as num).toDouble(),
            ),
          ),
        );
      });
    });
  }
}
