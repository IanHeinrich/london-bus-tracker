import 'dart:async';

import 'package:bustracker_server/src/common/clock.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';

import 'live_demand.dart';
import 'live_frame.dart';
import 'vehicle_store.dart';

/// The live state one server process keeps, shared by the poller and the
/// live endpoint: who is watching, and where the buses are.
class LivePipeline {
  LivePipeline({
    DateTime Function()? clock,
    this.maxStreams = defaultMaxStreams,
    this.snapshotSpacing = Limits.liveSnapshotSpacing,
    Future<void> Function(Duration)? delay,
  }) : clock = clock ?? utcNow,
       delay = delay ?? Future<void>.delayed {
    demand = LiveDemand(this.clock);
    store = VehicleStore(this.clock);
  }

  static const int defaultMaxStreams = Limits.maxOpenStreams;

  /// How old the last tick's frame may be for a new subscription's snapshot
  /// to reuse it rather than build another: the poll interval, so while
  /// polling a snapshot never rebuilds every vehicle.
  static const Duration frameReuse = Limits.livePollInterval;

  /// The process's pipeline. Tests replace it with one on a fake clock
  /// before calling the endpoint.
  static LivePipeline shared = LivePipeline();

  /// The time every live decision is made against: fix ages, flags, demand
  /// and the snapshot's `serverTime`.
  final DateTime Function() clock;

  /// Waits for a duration; live streams time out with it. Tests pass one
  /// they complete by hand.
  final Future<void> Function(Duration) delay;

  late final LiveDemand demand;

  late final VehicleStore store;

  /// The most live streams open at once; [tryOpenStream] refuses beyond it.
  final int maxStreams;

  /// The least real time between two snapshots on one live stream.
  final Duration snapshotSpacing;

  int _openStreams = 0;
  DateTime? _lastStreamRefusedAt;
  LiveFrame? _frame;
  final StreamController<LiveFrame> _frames =
      StreamController<LiveFrame>.broadcast();

  /// A fresh frame after each [tick], for live streams to send their deltas
  /// from. Delivered asynchronously, so no listener runs inside [tick].
  Stream<LiveFrame> get frames => _frames.stream;

  /// Builds a frame of every vehicle now and sends it on [frames]. The
  /// poller calls this after every poll attempt, failed or not, so streams
  /// see stale flags and forgotten buses even while the feed is down.
  void tick() => _frames.add(_frame = _build());

  /// The last frame if it was built no more than [maxAge] ago, otherwise a
  /// new one (which later calls may reuse).
  LiveFrame frame({Duration maxAge = frameReuse}) {
    final last = _frame;
    final age = last == null ? null : clock().difference(last.builtAt);
    if (age != null && !age.isNegative && age <= maxAge) return last!;
    return _frame = _build();
  }

  LiveFrame _build() {
    final now = clock();
    return LiveFrame(now, store.liveVehicles(now));
  }

  /// How many live streams are open.
  int get openStreams => _openStreams;

  /// When [tryOpenStream] last refused a stream; null if it never has.
  DateTime? get lastStreamRefusedAt => _lastStreamRefusedAt;

  /// Counts one more open stream, or returns false when [maxStreams] are
  /// open already. Each true must be matched by one [closeStream].
  bool tryOpenStream() {
    if (_openStreams >= maxStreams) {
      _lastStreamRefusedAt = clock();
      return false;
    }
    _openStreams++;
    return true;
  }

  /// Counts one stream closed.
  void closeStream() {
    if (_openStreams == 0) {
      throw StateError('closeStream() without a matching tryOpenStream()');
    }
    _openStreams--;
  }
}
