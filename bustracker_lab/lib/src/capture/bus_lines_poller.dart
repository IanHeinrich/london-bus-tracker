import 'package:bustracker_lab/src/capture/bus_lines.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';

/// The first wait before asking for the bus line list again after a
/// failure, doubled on each failure after.
const _retry = Duration(seconds: 30);

/// TfL's bus line list, `/Line/Mode/bus`, fetched at start and again a
/// [CaptureOptions.busLinesInterval] after it worked. On a failure the list
/// in hand, if any, is kept, and the fetch is tried again after a backoff.
class BusLinesPoller implements Poller {
  BusLinesPoller(this._context, DateTime start) : _next = start;

  final CaptureContext _context;
  DateTime _next;
  var _failures = 0;

  /// Every bus line, once `/Line/Mode/bus` has answered.
  List<String>? lines;

  /// Whether the list is needed: for arrivals on every line, or for route
  /// snapshots.
  bool get enabled =>
      _context.options.lines == null ||
      _context.options.routeSnapshotInterval != null;

  @override
  DateTime? get next => enabled ? _next : null;

  @override
  bool ready(DateTime now) => enabled && !now.isBefore(_next);

  @override
  Future<void> poll() async {
    final context = _context;
    final polledAt = context.env.clock();
    final List<String> ids;
    final int skipped;
    try {
      (ids, skipped) = busLineIds(
        decodeJsonBody(await context.get(context.tfl(['Line', 'Mode', 'bus']))),
      );
    } on Object catch (e, stack) {
      context.hour.source(busLinesKind).failed++;
      _failures++;
      _next = polledAt.add(
        backoff(_retry, _failures, context.options.maxBackoff),
      );
      context.error(busLinesKind, e, stack);
      return;
    }
    context.hour.source(busLinesKind)
      ..ok += 1
      ..records += ids.length
      ..skipped += skipped;
    _failures = 0;
    _next = polledAt.add(context.options.busLinesInterval);
    final before = lines;
    lines = ids;
    if (before == null) {
      context.log.info('${ids.length} bus lines');
    } else {
      final added = ids.toSet().difference(before.toSet()).length;
      final removed = before.toSet().difference(ids.toSet()).length;
      if (added > 0 || removed > 0) {
        context.log.info('${ids.length} bus lines ($added new, $removed gone)');
      }
    }
  }
}
