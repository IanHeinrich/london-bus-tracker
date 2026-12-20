import 'dart:convert';
import 'dart:math' as math;

import 'package:bustracker_lab/src/capture/bus_lines_poller.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/capture/tfl_arrival_rows.dart';

/// About twice the ~90,000 predictions live across every bus line at once.
const _maxPredictions = 200000;

/// TfL arrivals, `/Line/{ids}/Arrivals`, in rounds of
/// [CaptureOptions.tflBatchSize] lines a request. Writes a prediction only
/// when its expected time changes.
///
/// A round's requests are spread evenly across [CaptureOptions.tflInterval],
/// so every bus line costs about one request every interval / batches
/// rather than a burst. A round whose requests all failed backs off before
/// the next.
class ArrivalsPoller implements Poller {
  ArrivalsPoller(this._context, this._busLines, DateTime start) : _next = start;

  final CaptureContext _context;
  final BusLinesPoller _busLines;
  DateTime _next;
  var _failures = 0;

  // Each prediction's last expected time, least recently updated first.
  final _lastPrediction = <String, String>{};

  // The round in progress: its batches, the next one to ask for, when it
  // began and how its requests went.
  var _round = const <List<String>>[];
  var _batch = 0;
  late DateTime _roundStart;
  var _roundOk = false;
  var _roundFailed = false;

  /// The lines to record arrivals for: those given, or every bus line once
  /// known.
  List<String> get _lines =>
      _context.options.lines ?? _busLines.lines ?? const [];

  @override
  DateTime? get next => _lines.isEmpty ? null : _next;

  @override
  bool ready(DateTime now) => _lines.isNotEmpty && !now.isBefore(_next);

  /// One request of the round, starting a round if none is in progress.
  @override
  Future<void> poll() async {
    final context = _context;
    final options = context.options;
    if (_batch == 0) {
      final lines = _lines;
      _round = [
        for (var i = 0; i < lines.length; i += options.tflBatchSize)
          lines.sublist(i, math.min(i + options.tflBatchSize, lines.length)),
      ];
      _roundStart = context.env.clock();
      _roundOk = false;
      _roundFailed = false;
    }
    final batch = _round[_batch];
    final polledAt = context.env.clock();
    try {
      final (rows, skipped) = parseArrivalRows(
        decodeJsonBody(
          await context.get(context.tfl(['Line', batch.join(','), 'Arrivals'])),
        ),
      );
      context.hour
        ..tflOk += 1
        ..skippedRows += skipped;
      _roundOk = true;
      final lines = <String>[];
      for (final row in rows) {
        final key = row.dedupeKey;
        if (_lastPrediction[key] == row.expectedArrival) continue;
        remember(_lastPrediction, key, row.expectedArrival, _maxPredictions);
        lines.add(jsonEncode(row.toJson(polledAt: polledAt)));
      }
      context.write(
        arrivalsKind,
        lines,
        (hour) => hour.arrivals += lines.length,
      );
    } on Object catch (e, stack) {
      context.hour.tflFailed++;
      _roundFailed = true;
      context.error('tfl', e, stack);
    }

    // On schedule, or no faster than half the gap when catching up.
    final soonest = context.env.clock().add(
      options.tflInterval ~/ _round.length ~/ 2,
    );
    _batch++;
    final DateTime slot;
    if (_batch < _round.length) {
      slot = _roundStart.add(options.tflInterval * _batch ~/ _round.length);
    } else {
      _batch = 0;
      if (_roundFailed && !_roundOk) {
        _failures++;
        slot = _roundStart.add(
          backoff(options.tflInterval, _failures, options.maxBackoff),
        );
      } else {
        _failures = 0;
        slot = _roundStart.add(options.tflInterval);
      }
    }
    _next = slot.isBefore(soonest) ? soonest : slot;
  }

  String describe() {
    final options = _context.options;
    final lines = options.lines;
    if (lines != null && lines.isEmpty) return 'no TfL arrivals';
    return 'TfL arrivals for '
        '${lines == null ? 'every bus line (listed daily from /Line/Mode/bus)' : '${lines.length} lines'}, '
        '${options.tflBatchSize} lines a request, spread across a round every '
        '${compactDuration(options.tflInterval)}'
        '${options.tflAppKey == null ? ' (no app key)' : ''}';
  }
}
