import 'dart:async';

import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';

import 'fake_clock.dart';

/// A [LivePipeline] `delay` that never ends, so a stream waiting for its
/// first subscription never times out.
Future<void> neverTimesOut(Duration _) => Completer<void>().future;

/// Gives the process-wide live pipeline and per-client limits fresh state,
/// so one test's buses, demand and call counts never reach the next.
///
/// The pipeline runs on [clock] (the real one if null), with [maxStreams],
/// [snapshotSpacing] and [delay]. The limits are [limits], or ordinary ones on the real clock.
void resetSharedState({
  FakeClock? clock,
  int maxStreams = LivePipeline.defaultMaxStreams,
  Duration snapshotSpacing = Limits.liveSnapshotSpacing,
  Future<void> Function(Duration)? delay,
  ClientLimits? limits,
}) {
  LivePipeline.shared = LivePipeline(
    clock: clock?.call,
    maxStreams: maxStreams,
    snapshotSpacing: snapshotSpacing,
    delay: delay,
  );
  ClientLimits.shared = limits ?? ClientLimits();
}
