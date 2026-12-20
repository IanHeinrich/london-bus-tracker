import 'dart:async';

import 'package:bustracker_server/src/common/crash_log.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'live_frame.dart';
import 'live_pipeline.dart';
import 'live_viewport.dart';

/// One app's live stream: a snapshot for each [LiveSubscription] it sends,
/// then a delta after each [LivePipeline.tick].
///
/// Opening it counts as one call from its client, takes one of the
/// client's stream places ([ClientLimits.openStream]) and counts against
/// [LivePipeline.maxStreams]; its first valid subscription holds the
/// pipeline's demand. Closing it, however it closes, releases them all. A
/// stream with no subscription after [firstSubscriptionTimeout] is closed.
///
/// A subscription is checked as it arrives, but answered at most once per
/// [LivePipeline.snapshotSpacing]: one arriving sooner waits, replacing any
/// already waiting, and a tick answers a waiting one in place of its delta.
/// Each event is handled synchronously from start to finish, so a
/// subscription change and a tick never interleave. A failure ends this
/// stream only.
class LiveStream {
  LiveStream(
    this._pipeline,
    this._session,
    this._subscriptions, {
    required ClientLimits limits,
  }) : _limits = limits {
    _out = StreamController<LiveUpdate>(onListen: _open, onCancel: _close);
  }

  /// How long a new stream may wait for its first subscription before it
  /// is closed, so a client that never sends one does not keep a place
  /// under the cap.
  static const Duration firstSubscriptionTimeout = Duration(seconds: 15);

  final LivePipeline _pipeline;
  final ClientLimits _limits;
  final Session _session;
  final Stream<LiveSubscription> _subscriptions;
  late final StreamController<LiveUpdate> _out;

  StreamSubscription<LiveFrame>? _frames;
  StreamSubscription<LiveSubscription>? _input;

  /// Gives back the client's stream place; set once admitted.
  void Function()? _releaseClientPlace;
  bool _admitted = false;
  bool _holding = false;
  bool _closed = false;

  /// The subscription the app was last sent a snapshot for.
  _Selection? _selection;

  /// The latest subscription not yet answered.
  _Selection? _waiting;

  Timer? _snapshotTimer;

  /// Time since the last snapshot; not running before the first. Real
  /// time, not the pipeline clock: the spacing bounds work done, not
  /// anything a bus's age decides.
  final Stopwatch _sinceSnapshot = Stopwatch();

  /// The buses the app holds, by plate, as last sent.
  Map<String, LiveVehicle> _sent = const {};

  /// The updates to send the app.
  Stream<LiveUpdate> get updates => _out.stream;

  void _open() {
    final void Function() releaseClientPlace;
    try {
      _limits.admit(_session);
      releaseClientPlace = _limits.openStream(_session);
    } on RateLimitedException catch (e, stackTrace) {
      _fail(e, stackTrace);
      return;
    }
    if (!_pipeline.tryOpenStream()) {
      releaseClientPlace();
      _fail(
        TooManyStreamsException(
          message: 'Too many live streams are open. Try again later.',
        ),
        StackTrace.current,
      );
      return;
    }
    _releaseClientPlace = releaseClientPlace;
    _admitted = true;
    _frames = _pipeline.frames.listen((frame) => _guarded(() => _tick(frame)));
    _input = _subscriptions.listen(
      (subscription) => _guarded(() => _subscribe(subscription)),
      // The app's side failed; it gets nothing more from this stream.
      onError: (Object _) => _end(),
    );
    unawaited(
      _pipeline.delay(firstSubscriptionTimeout).then((_) {
        if (_selection == null && _waiting == null) _end();
      }),
    );
  }

  void _subscribe(LiveSubscription subscription) {
    _waiting = _Selection(subscription);
    if (!_holding) {
      _holding = true;
      _pipeline.demand.hold();
    }
    if (_snapshotTimer != null) return;
    final wait = _sinceSnapshot.isRunning
        ? _pipeline.snapshotSpacing - _sinceSnapshot.elapsed
        : Duration.zero;
    if (wait <= Duration.zero) {
      _sendSnapshot(_pipeline.frame());
      return;
    }
    _snapshotTimer = Timer(
      wait,
      () => _guarded(() => _sendSnapshot(_pipeline.frame())),
    );
  }

  void _tick(LiveFrame frame) {
    // A delta for a selection the app has already replaced would be undone
    // at once by the snapshot, so the snapshot goes now instead.
    if (_waiting != null) {
      _sendSnapshot(frame);
    } else {
      _sendDelta(frame);
    }
  }

  /// Answers the waiting subscription from [frame].
  void _sendSnapshot(LiveFrame frame) {
    final selection = _waiting;
    _snapshotTimer?.cancel();
    _snapshotTimer = null;
    if (selection == null) return;
    _waiting = null;
    _selection = selection;
    _sinceSnapshot
      ..reset()
      ..start();
    final now = _pipeline.clock();
    final current = selection.select(frame);
    _sent = {for (final v in current.vehicles) v.plate: v};
    _out.add(
      LiveUpdate(
        serverTime: now,
        isSnapshot: true,
        vehicles: current.vehicles,
        removed: [],
        truncated: current.truncated,
      ),
    );
  }

  void _sendDelta(LiveFrame frame) {
    final selection = _selection;
    if (selection == null) return;
    final current = selection.select(frame);
    final next = {for (final v in current.vehicles) v.plate: v};
    _out.add(
      LiveUpdate(
        serverTime: frame.builtAt,
        isSnapshot: false,
        vehicles: [
          for (final v in current.vehicles)
            if (_changed(_sent[v.plate], v)) v,
        ],
        removed: [
          for (final plate in _sent.keys)
            if (!next.containsKey(plate)) plate,
        ],
        truncated: current.truncated,
      ),
    );
    _sent = next;
  }

  void _guarded(void Function() action) {
    if (_closed) return;
    try {
      action();
    } catch (e, stackTrace) {
      // Any Object: whatever went wrong ends this stream, not the process's
      // other streams or the tick that triggered it.
      _fail(e, stackTrace);
    }
  }

  /// Ends the stream with [error]. A [SerializableException] (a refused box,
  /// a client over its limits or the stream cap) reaches the app as itself;
  /// anything else is logged and reaches it as a closed connection.
  void _fail(Object error, StackTrace stackTrace) {
    if (_closed) return;
    if (error is! SerializableException) {
      unawaited(_logCrash(error, stackTrace));
    }
    _out.addError(error, stackTrace);
    _end();
  }

  void _end() {
    if (_out.isClosed) return;
    unawaited(_out.close());
    unawaited(_close());
  }

  /// Releases what the stream took. Runs once, whether the app cancelled,
  /// the connection dropped, the stream failed or it timed out.
  Future<void> _close() async {
    if (_closed) return;
    _closed = true;
    _snapshotTimer?.cancel();
    if (_holding) _pipeline.demand.release();
    if (_admitted) {
      _pipeline.closeStream();
      _releaseClientPlace?.call();
    }
    final frames = _frames;
    final input = _input;
    _frames = null;
    _input = null;
    await frames?.cancel();
    await input?.cancel();
  }

  Future<void> _logCrash(Object error, StackTrace stackTrace) =>
      logCrash(_session, 'Live stream failed', error, stackTrace);
}

/// A checked [LiveSubscription].
class _Selection {
  _Selection(LiveSubscription subscription)
    : lineIds = normaliseLineIds(subscription.lineId, subscription.lineIds),
      focusedPlate = _blankToNull(subscription.focusedPlate?.trim()) {
    viewport = LiveViewport(
      subscription.minLat,
      subscription.minLon,
      subscription.maxLat,
      subscription.maxLon,
      limitSpan: lineIds.isEmpty,
    );
    if (!subscription.zoom.isFinite) {
      throw InvalidBoundsException(message: 'Zoom must be a finite number.');
    }
  }

  late final LiveViewport viewport;

  /// The lines wanted; empty for every line.
  final Set<String> lineIds;
  final String? focusedPlate;

  /// The viewport's buses, with the focused bus added when it is outside
  /// the viewport, off the line filter or beyond the cap.
  ({List<LiveVehicle> vehicles, bool truncated}) select(LiveFrame frame) {
    final inView = viewport.select(frame, lineIds: lineIds);
    final plate = focusedPlate;
    if (plate == null || inView.vehicles.any((v) => v.plate == plate)) {
      return inView;
    }
    final focused = frame[plate];
    if (focused == null) return inView;
    return (
      vehicles: [focused, ...inView.vehicles],
      truncated: inView.truncated,
    );
  }
}

String? _blankToNull(String? value) =>
    value == null || value.isEmpty ? null : value;

/// Whether the app needs [current] again, having last been sent [sent].
///
/// Every field but the flags is set when a fix is taken, so a new
/// `recordedAt` stands for any change in them; the flags age on their own.
bool _changed(LiveVehicle? sent, LiveVehicle current) {
  if (sent == null) return true;
  if (sent.recordedAt != current.recordedAt ||
      sent.direction != current.direction ||
      sent.lineId != current.lineId ||
      sent.flags.length != current.flags.length) {
    return true;
  }
  for (var i = 0; i < sent.flags.length; i++) {
    if (sent.flags[i] != current.flags[i]) return true;
  }
  return false;
}
