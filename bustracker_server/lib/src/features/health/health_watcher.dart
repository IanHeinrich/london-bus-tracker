import 'dart:async';
import 'dart:io' show ProcessInfo;

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/common/crash_log.dart';
import 'package:bustracker_server/src/features/health/email/email_sender.dart';
import 'package:bustracker_server/src/features/health/email/email_sender_selection.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

import 'tfl_health.dart';

/// The password key holding the address alerts go to. Unset, alerts are
/// only logged. In production: `SERVERPOD_PASSWORD_alertEmail`.
const String alertEmailPasswordKey = 'alertEmail';

/// The password key holding the server's memory limit in MB, which the
/// memory alert is measured against. In production:
/// `SERVERPOD_PASSWORD_memoryLimitMb`.
const String memoryLimitPasswordKey = 'memoryLimitMb';

/// What the health watcher alerts on, each kind on its own.
enum HealthAlert {
  tflBudgetLow('TfL budget low'),
  tflFailing('TfL requests failing'),
  streamCapHit('Live stream cap hit'),
  bodsStale('BODS feed stale'),
  memoryHigh('Memory near its limit');

  const HealthAlert(this.title);

  /// The alert's subject line, after the `[bustracker]` tag.
  final String title;
}

enum _State { ok, bad, unknown }

/// One check of one [HealthAlert]: whether it holds now, and the numbers
/// that say so.
class _Reading {
  const _Reading(this.state, this.detail);

  final _State state;
  final String detail;
}

/// What the watcher remembers about one [HealthAlert].
class _Watch {
  /// The first of the unbroken run of bad readings up to now.
  DateTime? badSince;

  DateTime? alertedAt;

  /// Whether an alert went and its recovery has not.
  bool alerting = false;
}

/// Checks the server's health every minute and emails the operator when it
/// struggles: at most one alert per kind an hour, and one "recovered" email
/// when a condition that alerted clears.
///
/// In-process, like the live poller: the state is a minute's readings and
/// what has been sent, none worth a table, and a restart begins afresh.
///
/// [check] does one round. [budget], [tfl] and [pipeline] default to the
/// process's shared ones, read at each check so a test's replacement is
/// seen.
class HealthWatcher {
  HealthWatcher({
    required EmailSender sender,
    required String? alertEmail,
    TflBudget? budget,
    TflHealth? tfl,
    LivePipeline? pipeline,
    int Function()? readRss,
    this.memoryLimitBytes = defaultMemoryLimitBytes,
    DateTime Function()? clock,
  }) : _sender = sender,
       _alertEmail = (alertEmail == null || alertEmail.isEmpty)
           ? null
           : alertEmail,
       _budget = budget,
       _tfl = tfl,
       _pipeline = pipeline,
       _readRss = readRss ?? _currentRss,
       _clock = clock ?? utcNow;

  static const Duration interval = Duration(minutes: 1);

  /// How long a sustained condition must hold before it alerts.
  static const Duration sustainFor = Duration(minutes: 5);

  static const Duration repeatAfter = Duration(hours: 1);

  /// The share of the TfL burst under which the budget is low.
  static const double tflBudgetLowShare = 0.2;

  /// How recent a refused stream must be to count.
  static const Duration streamCapWindow = Duration(minutes: 1);

  /// The share of [memoryLimitBytes] above which memory is high.
  static const double memoryHighShare = 0.85;

  /// The server container's `mem_limit` in `deploy/compose.yaml`.
  static const int defaultMemoryLimitBytes = 448 * _mb;

  final EmailSender _sender;
  final String? _alertEmail;
  final TflBudget? _budget;
  final TflHealth? _tfl;
  final LivePipeline? _pipeline;
  final int Function() _readRss;
  final DateTime Function() _clock;

  final int memoryLimitBytes;

  final Map<HealthAlert, _Watch> _watches = {
    for (final kind in HealthAlert.values) kind: _Watch(),
  };

  /// Reads every condition once and sends whatever alert or recovery is
  /// due. Never throws for a failed send; logs it.
  Future<void> check(Session session) async {
    final now = _clock();
    final readings = {
      HealthAlert.tflBudgetLow: _tflBudget(),
      HealthAlert.tflFailing: _tflFailing(now),
      HealthAlert.streamCapHit: _streamCap(now),
      HealthAlert.bodsStale: _bodsStale(now),
      HealthAlert.memoryHigh: _memory(),
    };
    for (final MapEntry(key: kind, value: reading) in readings.entries) {
      await _update(session, kind, reading, now);
    }
  }

  Future<void> _update(
    Session session,
    HealthAlert kind,
    _Reading reading,
    DateTime now,
  ) async {
    final watch = _watches[kind]!;
    switch (reading.state) {
      case _State.unknown:
        watch.badSince = null;
      case _State.ok:
        watch.badSince = null;
        if (!watch.alerting) return;
        watch.alerting = false;
        await _send(
          session,
          subject: '[bustracker] Recovered: ${kind.title}',
          text:
              'Recovered: ${kind.title}.\n\n'
              'Cleared at: ${_time(now)}\n'
              'Now: ${reading.detail}\n',
          recovered: true,
        );
      case _State.bad:
        final since = watch.badSince ??= now;
        if (_sustained(kind) && now.difference(since) < sustainFor) return;
        final last = watch.alertedAt;
        if (last != null && now.difference(last) < repeatAfter) return;
        watch.alertedAt = now;
        watch.alerting = true;
        await _send(
          session,
          subject: '[bustracker] ${kind.title}',
          text:
              '${kind.title}.\n\n'
              'Since: ${_time(since)}\n'
              'Now: ${reading.detail}\n\n'
              'Checked every minute. At most one alert of this kind an '
              'hour; another email comes when it clears.\n',
          recovered: false,
        );
    }
  }

  /// The kinds whose reading is one moment's, so they alert only once it
  /// has held for [sustainFor]. The others judge a span themselves.
  static bool _sustained(HealthAlert kind) => switch (kind) {
    HealthAlert.tflBudgetLow ||
    HealthAlert.tflFailing ||
    HealthAlert.bodsStale => true,
    HealthAlert.streamCapHit || HealthAlert.memoryHigh => false,
  };

  _Reading _tflBudget() {
    final budget = _budget ?? TflBudget.shared;
    final left = budget.tokensLeft();
    final detail =
        '${left.toStringAsFixed(1)} of ${budget.capacity} requests left; '
        'refills at ${budget.perMinute.toStringAsFixed(0)} a minute.';
    final low = left < budget.capacity * tflBudgetLowShare;
    return _Reading(low ? _State.bad : _State.ok, detail);
  }

  /// Bad while no request has succeeded since a failure in the last
  /// [sustainFor]; unknown when failing but with no request since.
  _Reading _tflFailing(DateTime now) {
    final tfl = _tfl ?? TflHealth.shared;
    final since = tfl.failingSince;
    final last = tfl.lastFailureAt;
    if (since == null || last == null) {
      return const _Reading(_State.ok, 'TfL requests are succeeding.');
    }
    final detail =
        '${tfl.failures} failed since ${_time(since)} with none succeeding; '
        'the last at ${_time(last)}.';
    final recent = now.difference(last) < sustainFor;
    return _Reading(recent ? _State.bad : _State.unknown, detail);
  }

  _Reading _streamCap(DateTime now) {
    final pipeline = _pipeline ?? LivePipeline.shared;
    final refused = pipeline.lastStreamRefusedAt;
    final hit = refused != null && now.difference(refused) < streamCapWindow;
    final detail =
        '${pipeline.openStreams} of ${pipeline.maxStreams} live streams '
        'open; the last refused at '
        '${refused == null ? 'never' : _time(refused)}.';
    return _Reading(hit ? _State.bad : _State.ok, detail);
  }

  /// Bad while someone is watching and no new fix has come within the last
  /// [interval]; unknown while nobody is, as the poller then idles by
  /// design.
  _Reading _bodsStale(DateTime now) {
    final pipeline = _pipeline ?? LivePipeline.shared;
    final last = pipeline.store.lastAcceptedAt;
    final detail =
        'the last new vehicle fix came at '
        '${last == null ? 'never (since the server started)' : _time(last)}.';
    if (!pipeline.demand.isActive) {
      return _Reading(_State.unknown, 'Nobody is watching; $detail');
    }
    final stale = last == null || now.difference(last) >= interval;
    return _Reading(
      stale ? _State.bad : _State.ok,
      'Someone is watching; $detail',
    );
  }

  _Reading _memory() {
    final rss = _readRss();
    final share = rss / memoryLimitBytes;
    final detail =
        '${rss ~/ _mb} MB resident of a ${memoryLimitBytes ~/ _mb} MB limit '
        '(${(share * 100).toStringAsFixed(0)}%).';
    return _Reading(share > memoryHighShare ? _State.bad : _State.ok, detail);
  }

  /// Logs the alert, then emails it when an address is configured.
  Future<void> _send(
    Session session, {
    required String subject,
    required String text,
    required bool recovered,
  }) async {
    final payload = {'subject': subject, 'text': text};
    if (recovered) {
      await session.logger.info('Health alert', payload: payload);
    } else {
      await session.logger.warning('Health alert', payload: payload);
    }
    final to = _alertEmail;
    if (to == null) return;
    try {
      await _sender.sendAlert(session, email: to, subject: subject, text: text);
    } on Exception catch (e) {
      // EmailSendException carries no recipient; nothing else here does.
      await session.logger.warning(
        'Health alert email failed',
        exception: e,
        payload: {'subject': subject},
      );
    }
  }
}

/// Starts the process's health watcher: a [HealthWatcher.check] every
/// [HealthWatcher.interval], each in its own session, skipping a tick while
/// the last check is still sending. Call once, after `pod.start()`, and
/// [HealthWatcherRun.stop] it at shutdown.
HealthWatcherRun startHealthWatcher(Serverpod pod) {
  final limitMb = int.tryParse(pod.getPassword(memoryLimitPasswordKey) ?? '');
  return HealthWatcherRun._(
    pod,
    HealthWatcher(
      sender: selectEmailSender(pod),
      alertEmail: pod.getPassword(alertEmailPasswordKey),
      memoryLimitBytes: limitMb != null && limitMb > 0
          ? limitMb * _mb
          : HealthWatcher.defaultMemoryLimitBytes,
    ),
  );
}

/// The process's running health watcher, from [startHealthWatcher].
class HealthWatcherRun {
  HealthWatcherRun._(this._pod, this._watcher) {
    _timer = Timer.periodic(HealthWatcher.interval, (_) {
      _running ??= _check().whenComplete(() => _running = null);
    });
  }

  final Serverpod _pod;
  final HealthWatcher _watcher;
  late final Timer _timer;
  Future<void>? _running;

  /// Starts no more checks, and completes once any check already running
  /// has finished, so none reads the database or sends an email after the
  /// pool has closed.
  Future<void> stop() async {
    _timer.cancel();
    await _running;
  }

  Future<void> _check() async {
    Session? session;
    try {
      session = await _pod.createSession(enableLogging: false);
      await _watcher.check(session);
    } catch (e, stackTrace) {
      // Any Object: one bad check must not stop the next.
      await logCrash(session, 'Health check crashed', e, stackTrace);
    } finally {
      try {
        await session?.close();
      } catch (e, stackTrace) {
        await logCrash(
          null,
          'Health check session close failed',
          e,
          stackTrace,
        );
      }
    }
  }
}

const int _mb = 1024 * 1024;

String _time(DateTime at) {
  final utc = at.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)} UTC';
}

int _currentRss() => ProcessInfo.currentRss;
