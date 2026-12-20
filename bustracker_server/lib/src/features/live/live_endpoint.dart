import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/network/ids.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'live_pipeline.dart';
import 'live_stream.dart';
import 'live_viewport.dart';

/// Live bus positions.
///
/// Public, within each client's [Limits]; every call, and opening a
/// stream, may throw [RateLimitedException]. Each call counts as someone
/// watching, and an open stream holds demand for its whole life, which
/// keeps the feed polled.
class LiveEndpoint extends Endpoint {
  static const int maxVehicles = LiveViewport.maxVehicles;

  /// Every live bus on [lineId] (e.g. `73` or `N73`), wherever it is:
  /// outbound first, then inbound, then any with no direction, each along
  /// the route in order of `s`, those with none last. At most [maxVehicles];
  /// `truncated` says whether any were left out. An unknown line gives none.
  ///
  /// Counts as someone watching, so the feed stays polled while the app
  /// polls this.
  Future<LiveSnapshot> lineVehicles(Session session, String lineId) async {
    ClientLimits.shared.admit(session);
    final live = LivePipeline.shared;
    live.demand.touch();
    final now = live.clock();
    final vehicles = live.store.liveVehicles(
      now,
      lineId: normaliseLineId(lineId),
    )..sort(_alongLine);
    return LiveSnapshot(
      serverTime: now,
      vehicles: vehicles.take(maxVehicles).toList(),
      truncated: vehicles.length > maxVehicles,
    );
  }

  /// The live map's stream. Send a [LiveSubscription] to start and another
  /// whenever the viewport, line filter or followed bus changes.
  ///
  /// Each subscription is answered at once with a snapshot
  /// ([LiveUpdate.isSnapshot]) that replaces the app's set of buses; a
  /// burst of subscriptions is answered once, for the latest
  /// ([Limits.liveSnapshotSpacing]). After each poll attempt, failed or
  /// not, comes a delta: buses added or whose fix, flags, direction or line
  /// changed, and the plates of any that left or were forgotten. The
  /// selection is the snapshot's (at most [maxVehicles], nearest the centre)
  /// plus the followed bus wherever it is.
  ///
  /// Fails with [RateLimitedException] when the client is over its call
  /// allowance or already holds [Limits.streamsPerClient] streams, with
  /// [TooManyStreamsException] when the process is at its stream cap, and
  /// with [InvalidBoundsException] for a subscription whose box
  /// [LiveViewport] refuses. Any of them ends the stream; open a new one to
  /// go on. A stream that sends no subscription within
  /// [LiveStream.firstSubscriptionTimeout] is closed.
  Stream<LiveUpdate> subscribe(
    Session session,
    Stream<LiveSubscription> subscriptions,
  ) => LiveStream(
    LivePipeline.shared,
    session,
    subscriptions,
    limits: ClientLimits.shared,
  ).updates;
}

int _alongLine(LiveVehicle a, LiveVehicle b) {
  final byDirection = (a.direction?.index ?? RouteDirection.values.length)
      .compareTo(b.direction?.index ?? RouteDirection.values.length);
  if (byDirection != 0) return byDirection;
  final sa = a.s;
  final sb = b.s;
  if (sa != null && sb != null && sa != sb) return sa.compareTo(sb);
  if ((sa == null) != (sb == null)) return sa == null ? 1 : -1;
  return a.plate.compareTo(b.plate);
}
