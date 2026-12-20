import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/hourly_files.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// The pause reason of an hour whose write failed, which a free space
/// check does not lift.
const writeFailedReason = 'write failed';

/// One UTC hour of the capture: its open files and what it recorded, for
/// its line in [manifestName].
class Hour {
  Hour(this.start, this.freeBytes, this.pauseReason);

  final DateTime start;

  /// Free space as last read: from the hour before until this hour's
  /// check answers. Null if it could not be read.
  int? freeBytes;

  /// Why the hour writes nothing, or null while it writes.
  String? pauseReason;

  bool get paused => pauseReason != null;

  DateTime get end => start.add(const Duration(hours: 1));

  /// The files being written, by kind.
  final openFiles = <String, HourlyGzipFile>{};

  /// The names of the files closed.
  final files = <String>[];

  final sources = <String, SourceStats>{};

  var bodsOk = 0;
  var bodsFailed = 0;
  var tflOk = 0;
  var tflFailed = 0;
  var fixes = 0;
  var arrivals = 0;
  var skippedRows = 0;
  final vehiclesSeen = <String>{};
  final vehiclesWithFix = <String>{};

  /// Error counts by `feed type`.
  final errors = <String, int>{};

  SourceStats source(String kind) => sources.putIfAbsent(kind, SourceStats.new);

  /// The hour's manifest line, with a stats entry for each of
  /// [sourceKinds] whether it ran or not.
  Map<String, Object?> toJson({
    required DateTime closedAt,
    required Iterable<String> sourceKinds,
  }) => {
    'hour': isoUtc(start),
    'closedAt': isoUtc(closedAt),
    'freeBytes': freeBytes,
    'paused': paused,
    if (paused) 'pauseReason': pauseReason,
    'bodsOk': bodsOk,
    'bodsFailed': bodsFailed,
    'tflOk': tflOk,
    'tflFailed': tflFailed,
    'fixes': fixes,
    'vehiclesSeen': vehiclesSeen.length,
    'vehiclesWithFix': vehiclesWithFix.length,
    'arrivals': arrivals,
    'skippedRows': skippedRows,
    'sources': {
      for (final kind in sourceKinds)
        kind: (sources[kind] ?? SourceStats()).toJson(),
    },
    'errors': errors,
    'files': files,
  };

  /// The hour's log line.
  String describe() {
    var ok = 0;
    var failed = 0;
    var records = 0;
    for (final stats in sources.values) {
      ok += stats.ok;
      failed += stats.failed;
      records += stats.records;
    }
    final free = freeBytes;
    return 'hour ${hourStem('', start).substring(1)}: '
        'bods $bodsOk ok $bodsFailed failed, '
        'tfl $tflOk ok $tflFailed failed, '
        '$fixes fixes from ${vehiclesWithFix.length} vehicles, '
        '$arrivals arrivals, '
        'other sources $ok ok $failed failed $records records, '
        '${free == null ? 'free space unknown' : '${formatGigabytes(free)} free'}'
        '${paused ? ', paused' : ''}';
  }
}

/// One source's requests and records within an hour.
class SourceStats {
  var ok = 0;
  var failed = 0;
  var records = 0;
  var skipped = 0;

  Map<String, int> toJson() => {
    'ok': ok,
    'failed': failed,
    'records': records,
    'skipped': skipped,
  };
}

/// The start of the UTC hour holding [time].
DateTime hourOf(DateTime time) {
  final t = time.toUtc();
  return DateTime.utc(t.year, t.month, t.day, t.hour);
}

String formatGigabytes(int bytes) =>
    '${(bytes / gigabyte).toStringAsFixed(1)} GB';
