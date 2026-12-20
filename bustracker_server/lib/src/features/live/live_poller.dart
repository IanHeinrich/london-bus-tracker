import 'dart:async';
import 'dart:io' show Platform, pid;
import 'dart:math' as math;

import 'package:bustracker_server/src/common/crash_log.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/feeds/bods/bods_siri_vm_source.dart';
import 'package:bustracker_server/src/feeds/bods/vehicle_position_source.dart';
import 'package:http/http.dart' as http;
import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

import 'live_pipeline.dart';
import 'poller_lease.dart';

/// What one [LivePoller.pollOnce] did.
enum PollOutcome {
  /// The feed was fetched and ingested.
  polled,

  /// Nobody is watching, so nothing was fetched.
  noDemand,

  /// No BODS key is configured, so nothing was fetched.
  noApiKey,

  /// Another instance holds the lease.
  leaseHeldElsewhere,

  /// The fetch failed; the failure was logged.
  failed,
}

/// Polls the live vehicle feed into the [LivePipeline]'s store while anyone
/// is watching.
///
/// A long-lived loop inside the server process ([run]), started after
/// `pod.start()`: FutureCalls suit daily jobs, not 15-second loops. Only one
/// instance polls at a time, through a [PollerLease], so an old container
/// still draining during a deploy does not poll alongside the new one.
class LivePoller {
  LivePoller(
    this._pipeline, {
    required VehiclePositionSource Function(String apiKey) sourceFor,
    String? Function(Session session)? readApiKey,
    this.interval = defaultInterval,
    Duration leaseDuration = defaultLeaseDuration,
    String? instanceId,
    Future<void> Function(Duration)? delay,
  }) : _sourceFor = sourceFor,
       _readApiKey = readApiKey ?? _passwordsApiKey,
       _delay = delay ?? Future<void>.delayed,
       _lease = PollerLease(
         name: leaseName,
         holder: instanceId ?? _instanceId(),
         duration: leaseDuration,
         clock: _pipeline.clock,
       ) {
    if (leaseDuration <= interval) {
      throw ArgumentError.value(
        leaseDuration,
        'leaseDuration',
        'must be longer than the interval',
      );
    }
  }

  static const Duration defaultInterval = Limits.livePollInterval;

  /// How long one poll's hold on the lease lasts.
  ///
  /// The lease is renewed just before each fetch. The next renewal comes at
  /// worst one interval plus one poll later, and a poll can take up to
  /// twice the BODS source's 30 s timeout (answer, then body), so three
  /// minutes leaves room to spare. A crashed holder blocks another instance
  /// for at most this long; a stopped one releases at once.
  static const Duration defaultLeaseDuration = Duration(minutes: 3);

  /// The lease row's name.
  static const String leaseName = 'bods-vehicles';

  final LivePipeline _pipeline;
  final VehiclePositionSource Function(String apiKey) _sourceFor;
  final String? Function(Session session) _readApiKey;
  final Future<void> Function(Duration) _delay;
  final PollerLease _lease;

  /// The time from the start of one poll to the start of the next.
  final Duration interval;

  (String, VehiclePositionSource)? _source;
  bool _warnedNoKey = false;
  final Completer<void> _stopped = Completer<void>();
  Future<void>? _running;

  /// Polls once if anyone is watching, a key is configured and this
  /// instance holds the lease. Never throws for a feed failure; logs it.
  ///
  /// Whenever anyone is watching, ends with a [LivePipeline.tick], whatever
  /// the outcome, so live streams send stale flags and removals even while
  /// the feed is failing.
  Future<PollOutcome> pollOnce(Session session) async {
    if (!_pipeline.demand.isActive) return PollOutcome.noDemand;
    try {
      return await _poll(session);
    } finally {
      _pipeline.tick();
    }
  }

  Future<PollOutcome> _poll(Session session) async {
    final key = _readApiKey(session);
    if (key == null || key.isEmpty) {
      if (!_warnedNoKey) {
        _warnedNoKey = true;
        await session.logger.warning(
          'No bodsApiKey in passwords; live polling is idle',
        );
      }
      return PollOutcome.noApiKey;
    }
    _warnedNoKey = false;

    if (!await _lease.tryAcquire(session)) {
      return PollOutcome.leaseHeldElsewhere;
    }

    final VehicleBatch batch;
    try {
      batch = await _currentSource(key).fetch();
    } on Exception catch (e) {
      // BodsRequestException carries a redacted URL; nothing else here
      // quotes the request.
      await session.logger.warning('Live vehicle poll failed', exception: e);
      return PollOutcome.failed;
    }
    final report = await _pipeline.store.ingest(session, batch);
    await session.logger.debug(
      'Live vehicle poll',
      payload: {
        ...report.toLogPayload(),
        'skipped': batch.skipped,
        'responseTimestamp': batch.responseTimestamp.toIso8601String(),
      },
    );
    return PollOutcome.polled;
  }

  /// One source per key, so a changed key takes effect without a restart.
  VehiclePositionSource _currentSource(String key) {
    final current = _source;
    if (current != null && current.$1 == key) return current.$2;
    final source = _sourceFor(key);
    _source = (key, source);
    return source;
  }

  /// Polls every [interval] while demand is active, and waits for the next
  /// [LiveDemand.touch] while it is not, until [stop].
  ///
  /// Each poll runs in a session from [openSession], closed afterwards.
  /// The wait after a poll is [interval] less the poll's own time on the
  /// pipeline clock. Once stopped, releases the lease. Never throws.
  Future<void> run(Future<Session> Function() openSession) =>
      _running ??= _run(openSession);

  Future<void> _run(Future<Session> Function() openSession) async {
    while (!_stopped.isCompleted) {
      if (!_pipeline.demand.isActive) {
        await Future.any([_pipeline.demand.nextTouch, _stopped.future]);
        continue;
      }
      final started = _pipeline.clock();
      await _guarded(openSession, pollOnce);
      if (_stopped.isCompleted) break;
      final elapsed = _pipeline.clock().difference(started);
      // A clock that stepped back waits a whole interval.
      final wait = elapsed.isNegative
          ? interval
          : (elapsed > interval ? Duration.zero : interval - elapsed);
      await Future.any([_delay(wait), _stopped.future]);
    }
    await _guarded(openSession, _lease.release);
  }

  /// Runs [action] in a fresh session, logging anything it throws.
  Future<void> _guarded(
    Future<Session> Function() openSession,
    Future<Object?> Function(Session session) action,
  ) async {
    Session? session;
    try {
      session = await openSession();
      await action(session);
    } catch (e, stackTrace) {
      // Any Object: an escaping error would end the loop for the life of
      // the process.
      await logCrash(session, _crashed, e, stackTrace);
    }
    try {
      await session?.close();
    } catch (e, stackTrace) {
      await logCrash(null, _crashed, e, stackTrace);
    }
  }

  /// Ends [run] at its next wait, after any poll in progress, and
  /// completes once [run] has released the lease, so another instance can
  /// take over at once.
  Future<void> stop() async {
    if (!_stopped.isCompleted) _stopped.complete();
    await _running;
  }
}

/// Starts the process's live poller on the BODS feed, unawaited, and returns
/// it for [LivePoller.stop] at shutdown. Call once, after `pod.start()`.
LivePoller startLivePoller(Serverpod pod) {
  final client = http.Client();
  final poller = LivePoller(
    LivePipeline.shared,
    sourceFor: (key) => BodsSiriVmSource(client, apiKey: key),
  );
  unawaited(poller.run(() => pod.createSession(enableLogging: false)));
  return poller;
}

const String _crashed = 'Live vehicle poll crashed';

String? _passwordsApiKey(Session session) => session.passwords['bodsApiKey'];

String _instanceId() {
  final random = math.Random.secure().nextInt(1 << 32).toRadixString(16);
  return '${Platform.localHostname}-$pid-$random';
}
