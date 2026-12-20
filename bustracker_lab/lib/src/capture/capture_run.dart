import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/src/capture/arrivals_poller.dart';
import 'package:bustracker_lab/src/capture/bods_poller.dart';
import 'package:bustracker_lab/src/capture/bus_lines_poller.dart';
import 'package:bustracker_lab/src/capture/capture_lock.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/error_log.dart';
import 'package:bustracker_lab/src/capture/extra_sources.dart';
import 'package:bustracker_lab/src/capture/healthcheck.dart';
import 'package:bustracker_lab/src/capture/hour_stats.dart';
import 'package:bustracker_lab/src/capture/hourly_files.dart';
import 'package:bustracker_lab/src/capture/poller.dart';
import 'package:bustracker_lab/src/capture/route_snapshot_poller.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// Records BODS fixes, TfL arrivals, route snapshots and traffic into
/// hourly files until [options]'s stop time or [environment]'s stop signal,
/// then closes the open hour.
///
/// Holds [captureLockName] in the output directory throughout, and throws
/// a [CaptureLockException], having touched nothing, if it cannot.
Future<void> runCapture(
  CaptureOptions options,
  CaptureEnvironment environment,
) => withCaptureLock(
  options.outDirectory,
  () => _CaptureRun(options, environment).run(),
);

class _CaptureRun {
  _CaptureRun(this.options, this.env)
    : log = CaptureLog(env, options),
      start = env.clock();

  final CaptureOptions options;
  final CaptureEnvironment env;
  final CaptureLog log;
  final DateTime start;

  late final context = CaptureContext(options, env, log);
  late final healthcheck = Healthcheck(env.http, log, options.healthcheckUrl);
  late final bods = BodsPoller(context, start);
  late final busLines = BusLinesPoller(context, start);
  late final arrivals = ArrivalsPoller(context, busLines, start);
  late final extra = extraSources(context, start);
  late final routes = RouteSnapshotPoller(context, busLines, bods);

  /// Every poller but BODS, in the order they go when several are due.
  /// They take turns in one lane beside the BODS polls.
  late final List<Poller> _lanePollers = [
    busLines,
    arrivals,
    ...extra,
    routes,
  ];

  /// The lane's poll in flight, if any.
  Future<void>? _lane;

  /// The free space check in flight, if any.
  Future<void>? _spaceCheck;

  /// The free space last read, which gates an hour's writes until its own
  /// check answers.
  int? _lastFree;

  Completer<void>? _wake;
  var _pauseLogged = false;

  Future<void> run() async {
    unawaited(
      env.stop.then((_) {
        context.stopping = true;
        _wakeUp();
      }),
    );
    for (final note in await recoverPartFiles(options.outDirectory)) {
      log.info(note);
    }
    await routes.load(start);
    final until = options.until;
    log.info(
      'capture to ${options.outDirectory}: BODS ${options.operatorRef} every '
      '${options.bodsInterval.inSeconds}s; ${arrivals.describe()}; '
      '${routes.describe(start)}; ${describeExtraSources(options)}'
      '${healthcheck.enabled ? '; health pings on' : ''}'
      '${until == null ? '' : '; until ${isoUtc(until)}'}',
    );
    healthcheck.ping('start');

    // Nothing polls yet, so the first check may be waited for.
    context.hour = Hour(hourOf(start), null, null);
    await _checkSpace(context.hour);
    try {
      while (!context.stopping) {
        final now = env.clock();
        if (until != null && !now.isBefore(until)) break;
        final hour = context.hour;
        if (!now.isBefore(hour.end)) {
          _closeHour(hour);
          final next = context.hour = Hour(
            hourOf(now),
            _lastFree,
            _pauseFor(_lastFree),
          );
          _startSpaceCheck(next);
          continue;
        }
        if (!hour.paused) {
          // BODS is polled here and waited for; nothing else ever is, so
          // a slow TfL or TomTom answer cannot hold a BODS poll up.
          if (bods.ready(now)) {
            await bods.poll();
            continue;
          }
          if (_lane == null) {
            final due = _lanePollers.where((p) => p.ready(now)).firstOrNull;
            if (due != null) {
              _startLane(due);
              continue;
            }
          }
        }
        final lane = _lane;
        final check = _spaceCheck;
        if (lane != null || check != null) {
          // An answer already in finishes on this turn of the event loop;
          // letting it schedule its next poll, or lift a pause, before the
          // sleep keeps the schedule exact under a test clock that jumps on
          // sleep.
          await Future<void>.delayed(Duration.zero);
          if (!identical(_lane, lane) || !identical(_spaceCheck, check)) {
            continue;
          }
        }
        var wakeAt = hour.end;
        if (!hour.paused) {
          for (final poller in [bods, if (_lane == null) ..._lanePollers]) {
            final next = poller.next;
            // A poller due but held back waits on BODS, which wakes the
            // loop anyway.
            if (next != null && next.isAfter(now)) {
              wakeAt = earliest(wakeAt, next);
            }
          }
        }
        if (until != null) wakeAt = earliest(wakeAt, until);
        await _sleep(wakeAt.difference(now));
      }
    } finally {
      await _lane;
      await _spaceCheck;
      _closeHour(context.hour, stopping: true);
      await context.flush();
      await healthcheck.flush();
      env.http.close();
      log.info('capture stopped');
    }
  }

  void _startLane(Poller poller) {
    final lane = _lane = poller.poll().catchError(
      (Object e, StackTrace stack) => context.error('capture', e, stack),
    );
    unawaited(
      lane.whenComplete(() {
        if (identical(_lane, lane)) _lane = null;
        _wakeUp();
      }),
    );
  }

  void _wakeUp() {
    final wake = _wake;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  Future<void> _sleep(Duration duration) async {
    if (duration <= Duration.zero || context.stopping) return;
    final wake = _wake = Completer<void>();
    unawaited(
      env.sleep(duration).then((_) {
        if (!wake.isCompleted) wake.complete();
      }),
    );
    await wake.future;
    _wake = null;
  }

  /// Why an hour with [free] bytes free writes nothing, or null if it
  /// writes.
  String? _pauseFor(int? free) {
    if (options.minFreeBytes <= 0) return null;
    if (free == null) return 'free space unknown';
    if (free < options.minFreeBytes) {
      return 'free space ${formatGigabytes(free)} is under the '
          '${formatGigabytes(options.minFreeBytes)} floor';
    }
    return null;
  }

  /// Checks [hour]'s free space beside the polls, so a slow `df` cannot
  /// hold up a BODS poll; until it answers, the hour writes or not as the
  /// last check said.
  void _startSpaceCheck(Hour hour) {
    final check = _spaceCheck = _checkSpace(hour);
    unawaited(
      check.whenComplete(() {
        if (identical(_spaceCheck, check)) _spaceCheck = null;
        _wakeUp();
      }),
    );
  }

  /// Reads the free space and pauses or resumes [hour]'s writes by it.
  Future<void> _checkSpace(Hour hour) async {
    int? free;
    try {
      free = await env.freeSpace(options.outDirectory);
    } on Exception {
      free = null;
    }
    _lastFree = hour.freeBytes = free;
    final pause = _pauseFor(free);
    if (hour.pauseReason != writeFailedReason) hour.pauseReason = pause;
    if (pause != null && free == null) {
      // Logged every hour: a capture that silently records nothing for
      // days is worse than a noisy log.
      log.warn(
        'WARNING: free space on ${options.outDirectory} cannot be read, '
        'so this hour records nothing; --min-free-gb 0 turns the guard off',
      );
      _pauseLogged = true;
    } else if (pause != null && !_pauseLogged) {
      log.warn('$pause: not writing, rechecking each hour');
      _pauseLogged = true;
    } else if (pause == null && _pauseLogged) {
      log.info('free space ${formatGigabytes(free ?? 0)}: writing again');
      _pauseLogged = false;
    }
  }

  /// Queues the close of [hour]: its files, its manifest line and its
  /// ping, as it is if the hour recorded BODS fixes, with `fail` if not.
  /// When [stopping], the hour is cut short, so only a success is pinged.
  void _closeHour(Hour hour, {bool stopping = false}) =>
      context.enqueue(() async {
        for (final file in hour.openFiles.values) {
          try {
            await file.close();
            hour.files.add(File(file.path).uri.pathSegments.last);
          } on FileSystemException catch (e, stack) {
            log.error(hour.errors, 'write', e, stack);
          }
        }
        hour.openFiles.clear();
        log.info(hour.describe());
        await _appendManifest(
          hour.toJson(
            closedAt: env.clock(),
            sourceKinds: [
              for (final source in extra) source.kind,
              if (busLines.enabled) busLinesKind,
              if (routes.enabled) routesKind,
            ],
          ),
        );
        if (hour.fixes > 0) {
          healthcheck.ping('');
        } else if (!stopping) {
          healthcheck.ping('fail');
        }
      });

  /// Appends [stats] as a line of [manifestName], first ending the last
  /// line if a crash cut it short, so one bad write spoils one line only.
  Future<void> _appendManifest(Map<String, Object?> stats) async {
    RandomAccessFile? manifest;
    try {
      manifest = await File(
        '${options.outDirectory}${Platform.pathSeparator}$manifestName',
      ).open(mode: FileMode.append);
      final length = await manifest.length();
      var lead = '';
      if (length > 0) {
        await manifest.setPosition(length - 1);
        if ((await manifest.read(1)).single != 0x0A) lead = '\n';
        await manifest.setPosition(length);
      }
      await manifest.writeString('$lead${jsonEncode(stats)}\n');
      await manifest.flush();
    } on FileSystemException catch (e, stack) {
      log.error(context.hour.errors, 'write', e, stack);
    } finally {
      await manifest?.close();
    }
  }
}
