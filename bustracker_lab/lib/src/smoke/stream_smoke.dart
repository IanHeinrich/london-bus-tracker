import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_lab/src/util/lat_lon_box.dart';

/// Opens the live stream. The real one is `client.live.subscribe`.
typedef LiveStreamOpener =
    Stream<LiveUpdate> Function(Stream<LiveSubscription> subscriptions);

/// The smoke client's default viewport: central London, inside the server's
/// size limit.
const smokeBox = LatLonBox(51.45, -0.20, 51.55, -0.05);

LiveSubscription _subscriptionTo(LatLonBox box) => LiveSubscription(
  minLat: box.minLat,
  minLon: box.minLon,
  maxLat: box.maxLat,
  maxLon: box.maxLon,
  zoom: 14,
);

/// What a smoke run saw.
class StreamSmokeResult {
  const StreamSmokeResult({
    required this.snapshots,
    required this.deltas,
    required this.snapshotsAfterChange,
    required this.elapsed,
    this.failure,
  });

  /// Snapshots received, the first included.
  final int snapshots;

  final int deltas;

  /// Snapshots received after the box was changed halfway.
  final int snapshotsAfterChange;

  final Duration elapsed;

  /// Why the run failed, with the error's type, or null when it passed.
  final String? failure;

  /// Whether a snapshot arrived and the stream stayed up for the duration.
  bool get passed => failure == null;
}

/// Subscribes to the live stream for [duration], printing each update through
/// [log], and changes the box once halfway so a second snapshot is expected.
///
/// Passes when a snapshot arrived and the stream neither errored nor ended
/// before [duration]. A stream the server refuses, or one that drops, fails
/// with the error's runtime type in [StreamSmokeResult.failure].
///
/// [close] runs at the end, after the stream is cancelled: the real client's
/// `closeStreamingMethodConnections`.
Future<StreamSmokeResult> runStreamSmoke({
  required LiveStreamOpener open,
  required Future<void> Function() close,
  required LatLonBox box,
  Duration duration = const Duration(seconds: 60),
  void Function(String line)? log,
}) async {
  final out = log ?? (_) {};
  final clock = Stopwatch()..start();
  var snapshots = 0;
  var deltas = 0;
  var snapshotsAfterChange = 0;
  var changed = false;
  String? failure;
  final finished = Completer<void>();

  String at() => '[${(clock.elapsedMilliseconds / 1000).toStringAsFixed(1)}s]';
  void fail(String reason) {
    failure ??= reason;
    if (!finished.isCompleted) finished.complete();
  }

  // Single-subscription, as the client's stream manager requires, and primed
  // before the stream is opened so the server has a subscription to answer.
  final subscriptions = StreamController<LiveSubscription>();
  subscriptions.add(_subscriptionTo(box));
  out('${at()} subscribing to $box');

  StreamSubscription<LiveUpdate>? updates;
  Timer? change;
  Timer? end;
  try {
    updates = open(subscriptions.stream).listen(
      (update) {
        if (update.isSnapshot) {
          snapshots++;
          if (changed) snapshotsAfterChange++;
        } else {
          deltas++;
        }
        out(
          '${at()} ${update.isSnapshot ? 'snapshot' : 'delta   '} '
          'vehicles=${update.vehicles.length} '
          'removed=${update.removed.length} '
          'truncated=${update.truncated} '
          'serverTime=${update.serverTime.toIso8601String()}',
        );
      },
      onError: (Object error, StackTrace _) {
        out('${at()} error ${error.runtimeType}: $error');
        fail('${error.runtimeType}: $error');
      },
      onDone: () => fail('StreamEnded: the stream closed before the run ended'),
    );
    change = Timer(duration ~/ 2, () {
      changed = true;
      out('${at()} changing the box to ${box.inner}');
      subscriptions.add(_subscriptionTo(box.inner));
    });
    end = Timer(duration, () {
      if (!finished.isCompleted) finished.complete();
    });
    await finished.future;
  } on Object catch (error) {
    failure ??= '${error.runtimeType}: $error';
  } finally {
    change?.cancel();
    end?.cancel();
    await updates?.cancel();
    try {
      await close().timeout(const Duration(seconds: 5));
    } on Object catch (error) {
      out('${at()} closing: ${error.runtimeType}: $error');
    }
    unawaited(subscriptions.close());
  }

  if (failure == null && snapshots == 0) {
    failure = 'NoSnapshot: the stream stayed up but sent no snapshot';
  }
  clock.stop();
  return StreamSmokeResult(
    snapshots: snapshots,
    deltas: deltas,
    snapshotsAfterChange: snapshotsAfterChange,
    elapsed: clock.elapsed,
    failure: failure,
  );
}
