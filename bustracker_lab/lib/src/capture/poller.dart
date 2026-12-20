import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/error_log.dart';
import 'package:bustracker_lab/src/capture/hour_stats.dart';
import 'package:bustracker_lab/src/capture/hourly_files.dart';

/// One thing the capture polls on its own schedule.
abstract interface class Poller {
  /// When it next wants to poll, or null while it has nothing scheduled.
  DateTime? get next;

  /// Whether it may poll at [now].
  bool ready(DateTime now);

  /// Polls once. Throws nothing: a failure is counted and logged.
  Future<void> poll();
}

/// What the pollers share: the options, the boundaries, the log, the hour
/// being written and the queue of writes to it.
class CaptureContext {
  CaptureContext(this.options, this.env, this.log);

  final CaptureOptions options;
  final CaptureEnvironment env;
  final CaptureLog log;

  late Hour hour;

  /// Set once the stop signal arrives.
  var stopping = false;

  Future<void> _writes = Future<void>.value();

  /// The body of a 200 response to [url]; anything else throws.
  Future<List<int>> get(Uri url) async {
    final response = await env.http.get(url);
    if (response.statusCode != 200) {
      throw HttpStatusException(response.statusCode);
    }
    return response.body;
  }

  /// A TfL Unified API URL for [path], with the app key if there is one.
  Uri tfl(List<String> path) {
    final key = options.tflAppKey;
    return tflApiUri.replace(
      pathSegments: path,
      queryParameters: key == null ? null : {'app_key': key},
    );
  }

  /// Counts and logs [error] from [feed] in the current hour.
  void error(
    String feed,
    Object error,
    StackTrace stack, {
    Duration window = defaultErrorLogWindow,
  }) => log.error(hour.errors, feed, error, stack, window: window);

  /// Runs [operation] after every write and file operation queued before
  /// it. Polls never wait for the disk, so a slow write cannot hold up a
  /// BODS poll, and the files still change in the order the polls ended.
  /// A throw is logged, and the queue carries on.
  void enqueue(Future<void> Function() operation) =>
      _writes = _writes.then((_) async {
        try {
          await operation();
        } on Object catch (e, stack) {
          error('write', e, stack);
        }
      });

  /// Completes when everything queued so far is done.
  Future<void> flush() => _writes;

  /// Queues [lines] for this hour's [kind] file, calling [written] with the
  /// hour once they are on disk. On a write failure the hour stops
  /// writing.
  void write(
    String kind,
    List<String> lines, [
    void Function(Hour hour)? written,
  ]) {
    if (lines.isEmpty) return;
    final hour = this.hour;
    enqueue(() async {
      if (hour.paused) return;
      try {
        var file = hour.openFiles[kind];
        if (file == null) {
          file = await HourlyGzipFile.open(
            options.outDirectory,
            kind,
            hour.start,
          );
          hour.openFiles[kind] = file;
        }
        await file.append(lines);
        written?.call(hour);
      } on FileSystemException catch (e, stack) {
        log.error(hour.errors, 'write', e, stack);
        hour.pauseReason = writeFailedReason;
        log.warn('writing stopped until the next hour');
      }
    });
  }
}

/// [body] as text. A malformed byte becomes U+FFFD rather than failing:
/// one bad byte from a feed should cost one field, not the whole poll.
String decodeBody(List<int> body) => utf8.decode(body, allowMalformed: true);

/// [body] decoded as JSON, as [decodeBody] reads it.
Object? decodeJsonBody(List<int> body) => jsonDecode(decodeBody(body));

/// Sets [key] to [value] in [map] as its most recent entry, evicting the
/// least recent beyond [cap], so a long run's memory stays bounded.
void remember(Map<String, String> map, String key, String value, int cap) {
  map
    ..remove(key)
    ..[key] = value;
  while (map.length > cap) {
    map.remove(map.keys.first);
  }
}
