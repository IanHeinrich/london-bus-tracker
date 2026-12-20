import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/src/capture/bods_poller.dart';
import 'package:bustracker_lab/src/capture/bus_lines.dart';
import 'package:bustracker_lab/src/capture/bus_lines_poller.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/error_log.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// A snapshot of every bus line's route sequence both ways, every
/// [CaptureOptions.routeSnapshotInterval].
///
/// Requests go one every [CaptureOptions.routeRequestGap], longer after
/// failures in a row, and only while the next BODS poll is clear of them. A
/// failed request goes to the back of the queue until it has been tried
/// [CaptureOptions.routeAttempts] times. The next snapshot is due an
/// interval after this one began, recorded in [routeSnapshotStateName] so a
/// restart does not take it again.
class RouteSnapshotPoller implements Poller {
  RouteSnapshotPoller(this._context, this._busLines, this._bods);

  final CaptureContext _context;
  final BusLinesPoller _busLines;
  final BodsPoller _bods;

  late DateTime _next;

  // The snapshot in progress, an empty queue between snapshots.
  final _queue = Queue<_RouteRequest>();
  late DateTime _snapshotStart;
  var _requests = 0;
  var _failures = 0;
  var _ok = 0;
  var _gaveUp = 0;

  Duration? get _interval => _context.options.routeSnapshotInterval;

  bool get enabled => _interval != null;

  bool get _hasLines => enabled && _busLines.lines != null;

  @override
  DateTime? get next => _hasLines ? _next : null;

  @override
  bool ready(DateTime now) =>
      _hasLines && !now.isBefore(_next) && _clearOfBods(now);

  /// Whether a request may start at [now]: only while the next BODS poll
  /// is more than [bodsClearance] off, or two thirds of the BODS interval
  /// if that is shorter, so a slow answer cannot delay it. Under a short
  /// BODS interval the full clearance would never come round; two thirds
  /// still leaves the first third after each poll.
  bool _clearOfBods(DateTime now) {
    final share = _context.options.bodsInterval * 2 ~/ 3;
    final clearance = share < bodsClearance ? share : bodsClearance;
    return _bods.next.difference(now) > clearance;
  }

  File get _stateFile => File(
    '${_context.options.outDirectory}${Platform.pathSeparator}'
    '$routeSnapshotStateName',
  );

  /// Schedules the first snapshot: an interval after the start of the last
  /// one to finish, from [routeSnapshotStateName]; [now] if that file is
  /// missing or unreadable. A snapshot cut short by a restart never wrote
  /// the file, so it runs again in full.
  Future<void> load(DateTime now) async {
    _next = now;
    final interval = _interval;
    if (interval == null) return;
    final DateTime last;
    try {
      final state = jsonDecode(await _stateFile.readAsString());
      final start = state is Map ? state['start'] : null;
      final parsed = start is String ? DateTime.tryParse(start) : null;
      if (parsed == null) throw const FormatException('no start time');
      last = parsed.toUtc();
    } on PathNotFoundException {
      return;
    } on Exception catch (e) {
      final detail = e is FormatException ? e.message : '$e';
      _context.log.warn(
        '$routesKind: ignoring an unreadable $routeSnapshotStateName: '
        '${e.runtimeType}: $detail',
      );
      return;
    }
    final due = last.add(interval);
    if (due.isAfter(now)) _next = due;
  }

  /// One route sequence request, starting a snapshot of every bus line both
  /// ways if none is in progress.
  @override
  Future<void> poll() async {
    final context = _context;
    final options = context.options;
    if (_queue.isEmpty) {
      _snapshotStart = context.env.clock();
      for (final line in _busLines.lines!) {
        for (final direction in routeDirections) {
          _queue.add(_RouteRequest(line, direction));
        }
      }
      _requests = _queue.length;
      _ok = 0;
      _gaveUp = 0;
      context.log.info(
        'route snapshot: $_requests route sequences, one every '
        '${compactDuration(options.routeRequestGap)}',
      );
    }
    final request = _queue.removeFirst();
    final polledAt = context.env.clock();
    try {
      final record = routeSequenceRecord(
        decodeJsonBody(
          await context.get(
            context.tfl([
              'Line',
              request.line,
              'Route',
              'Sequence',
              request.direction,
            ]),
          ),
        ),
        line: request.line,
        direction: request.direction,
        polledAt: polledAt,
      );
      context.hour.source(routesKind).ok++;
      _failures = 0;
      _ok++;
      context.write(
        routesKind,
        [jsonEncode(record)],
        (hour) => hour.source(routesKind).records++,
      );
    } on Object catch (e, stack) {
      context.hour.source(routesKind).failed++;
      _failures++;
      context.error(routesKind, e, stack, window: sourceErrorLogWindow);
      if (++request.attempts < options.routeAttempts) {
        _queue.add(request);
      } else {
        _gaveUp++;
      }
    }

    if (_queue.isNotEmpty) {
      _next = context.env.clock().add(
        backoff(options.routeRequestGap, _failures, options.maxBackoff),
      );
      return;
    }
    final start = _snapshotStart;
    _next = start.add(_interval!);
    final completed = context.env.clock();
    context.enqueue(() => _writeState(start, completed));
    context.log.info(
      'route snapshot done: $_ok of $_requests route sequences'
      '${_gaveUp == 0 ? '' : ', gave up on $_gaveUp'}; next at '
      '${isoUtc(_next)}',
    );
  }

  /// Records that the snapshot begun at [start] finished at [completed],
  /// written to a temporary file and renamed so a crash never leaves half a
  /// file. Queued behind the snapshot's records, so it is only written once
  /// they are.
  Future<void> _writeState(DateTime start, DateTime completed) async {
    final target = _stateFile;
    final temporary = File('${target.path}.tmp');
    try {
      await temporary.writeAsString(
        '${jsonEncode({'start': isoUtc(start), 'completed': isoUtc(completed)})}\n',
        flush: true,
      );
      await temporary.rename(target.path);
    } on FileSystemException catch (e, stack) {
      _context.error('write', e, stack);
    }
  }

  String describe(DateTime now) {
    final interval = _interval;
    if (interval == null) return 'no route snapshots';
    final options = _context.options;
    return 'route sequences of every bus line every '
        '${compactDuration(interval)}, one request every '
        '${compactDuration(options.routeRequestGap)}, '
        '${_next.isAfter(now) ? 'next at ${isoUtc(_next)}' : 'starting now'}';
  }
}

class _RouteRequest {
  _RouteRequest(this.line, this.direction);

  final String line;
  final String direction;
  var attempts = 0;
}
