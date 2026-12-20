import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';

import 'fake_arrivals_endpoint.dart';
import 'fake_cameras_endpoint.dart';
import 'fake_line_status_endpoint.dart';
import 'fake_network_endpoint.dart';
import 'fake_search_endpoint.dart';

export 'fake_arrivals_endpoint.dart';
export 'fake_cameras_endpoint.dart';
export 'fake_line_status_endpoint.dart';
export 'fake_network_endpoint.dart';
export 'fake_search_endpoint.dart';

/// The Serverpod client at the app's edge, with no server behind it. Its
/// endpoints are overridden here as screens start to call them.
///
/// The network endpoint holds the fake server's stops and lines; search
/// answers from them. No call needs a login: the app has no accounts.
class FakeClient extends Client {
  FakeClient() : super('http://bustracker.invalid/');

  late final _live = FakeLiveEndpoint(this);
  late final _network = FakeNetworkEndpoint(this);
  late final _arrivals = FakeArrivalsEndpoint(this);
  late final _search = FakeSearchEndpoint(this, _network);
  late final _cameras = FakeCamerasEndpoint(this);
  late final _lineStatus = FakeLineStatusEndpoint(this);

  @override
  FakeLiveEndpoint get live => _live;

  @override
  FakeNetworkEndpoint get network => _network;

  @override
  FakeArrivalsEndpoint get arrivals => _arrivals;

  @override
  FakeSearchEndpoint get search => _search;

  @override
  FakeCamerasEndpoint get cameras => _cameras;

  @override
  FakeLineStatusEndpoint get lineStatus => _lineStatus;

  /// How many times the app closed its streaming connections.
  int closedStreamingConnections = 0;

  /// The server's clock, which stamps snapshots and arrivals. [pumpApp]
  /// sets it to its [FakeClock] unless a test set it first.
  DateTime Function()? serverNow;

  /// The time the fake server stamps on what it sends now.
  DateTime get now => serverNow?.call() ?? DateTime.utc(2026, 12, 6, 12);

  @override
  Future<void> closeStreamingMethodConnections({
    Object? exception = const WebSocketClosedException(),
  }) async {
    closedStreamingConnections++;
    for (final stream in _live.streams) {
      stream.closedByClient();
    }
  }
}

/// The live endpoint: each `subscribe` opens a [FakeLiveStream] the test
/// scripts. While [heartbeat] is set, each stream also sends what the real
/// server sends unasked: an empty snapshot as it opens and an empty delta
/// every 15 s.
///
/// `lineVehicles` answers the buses in [lines] for that line id, stamped
/// with [FakeClient.now].
class FakeLiveEndpoint extends EndpointLive {
  FakeLiveEndpoint(super.caller);

  /// Every stream the app opened, oldest first.
  final streams = <FakeLiveStream>[];

  /// The stream the app opened last.
  FakeLiveStream get latest => streams.last;

  /// Each line's buses, by line id (lower case, as the server keeps it).
  final lines = <String, List<LiveVehicle>>{};

  /// Every lineVehicles request's line id, in order.
  final lineRequests = <String>[];

  /// Whether new streams send the server's own snapshot and heartbeats.
  bool heartbeat = false;

  @override
  Future<LiveSnapshot> lineVehicles(String lineId) async {
    lineRequests.add(lineId);
    return LiveSnapshot(
      serverTime: (caller as FakeClient).now,
      vehicles: List.of(lines[lineId.toLowerCase()] ?? const []),
      truncated: false,
    );
  }

  @override
  Stream<LiveUpdate> subscribe(Stream<LiveSubscription> subscriptions) {
    final client = caller as FakeClient;
    final stream = FakeLiveStream(
      subscriptions,
      serverNow: heartbeat ? () => client.now : null,
    );
    streams.add(stream);
    return stream.updates;
  }
}

/// One live stream: records the subscriptions the app sends up, and sends
/// down what the test tells it to. Given [serverNow], it also answers the
/// first subscription with an empty snapshot and then sends an empty delta
/// every [heartbeatInterval], stamped with it, as the real server does.
class FakeLiveStream {
  FakeLiveStream(
    Stream<LiveSubscription> subscriptions, {
    DateTime Function()? serverNow,
  }) {
    // Kept listening after the updates end, to see the app close its side.
    subscriptions.listen((subscription) {
      this.subscriptions.add(subscription);
      final problem = boundsProblem(subscription);
      if (problem != null) {
        refused = true;
        fail(InvalidBoundsException(message: problem));
        return;
      }
      if (serverNow != null && _heartbeats == null && !_updates.isClosed) {
        send(_empty(serverNow(), isSnapshot: true));
        _heartbeats = Timer.periodic(heartbeatInterval, (_) {
          if (!_updates.isClosed) send(_empty(serverNow(), isSnapshot: false));
        });
      }
    }, onDone: () => subscriptionsClosed = true);
    _updates = StreamController<LiveUpdate>(
      onCancel: () {
        cancelled = true;
        _heartbeats?.cancel();
      },
    );
  }

  /// How often the real server sends a delta, even an empty one.
  static const heartbeatInterval = Duration(seconds: 15);

  late final StreamController<LiveUpdate> _updates;
  Timer? _heartbeats;

  static LiveUpdate _empty(DateTime serverTime, {required bool isSnapshot}) =>
      LiveUpdate(
        serverTime: serverTime,
        isSnapshot: isSnapshot,
        vehicles: const [],
        removed: const [],
        truncated: false,
      );

  /// Every subscription the app sent on this stream, in order.
  final subscriptions = <LiveSubscription>[];

  /// Whether the app stopped listening to the updates.
  bool cancelled = false;

  /// Whether a subscription broke the server's bounds rule, failing the
  /// stream with [InvalidBoundsException].
  bool refused = false;

  /// Whether the app closed its side of the subscriptions.
  bool subscriptionsClosed = false;

  Stream<LiveUpdate> get updates => _updates.stream;

  /// Sends [update] down.
  void send(LiveUpdate update) => _updates.add(update);

  /// Fails the stream with [error], as a dropped socket or a refusal does.
  void fail(Object error) {
    _heartbeats?.cancel();
    if (_updates.isClosed) return;
    _updates.addError(error);
    unawaited(_updates.close());
  }

  /// What the client's `closeStreamingMethodConnections` does to an open
  /// stream: fails it with a closed-socket error.
  void closedByClient() => fail(const WebSocketClosedException());
}

/// The largest viewport the server accepts, in degrees: a copy of
/// `LiveViewport.maxLatSpan` and `maxLonSpan` in
/// bustracker_server/lib/src/features/live/live_viewport.dart.
const serverMaxLatSpan = 0.2;
const serverMaxLonSpan = 0.3;

/// The most lines one subscription may name: `LiveViewport.maxLines`.
const serverMaxLines = 20;

/// The lines [s] names, as `normaliseLineIds` in live_viewport.dart reads
/// them: `lineIds` when not empty, else `lineId`, trimmed and lower-cased,
/// blank ones dropped.
Set<String> subscribedLines(LiveSubscription s) {
  final named = s.lineIds;
  return {
    for (final id in (named == null || named.isEmpty) ? [?s.lineId] : named)
      if (id.trim().toLowerCase() case final line when line.isNotEmpty) line,
  };
}

/// Why the server would refuse [s], or null if it accepts it: a copy of
/// the checks in `LiveViewport`'s constructor and `normaliseLineIds`
/// (live_viewport.dart), which drop the span limit when the subscription
/// names lines.
String? boundsProblem(LiveSubscription s) {
  if ((s.lineIds?.length ?? 0) > serverMaxLines) return 'Too many lines.';
  final lines = subscribedLines(s);
  if (![s.minLat, s.minLon, s.maxLat, s.maxLon].every((v) => v.isFinite)) {
    return 'Bounds must be finite numbers.';
  }
  if (s.minLat < -90 || s.maxLat > 90 || s.minLon < -180 || s.maxLon > 180) {
    return 'Bounds are out of range.';
  }
  if (s.minLat > s.maxLat || s.minLon > s.maxLon) {
    return 'Bounds are inverted.';
  }
  if (lines.isEmpty &&
      (s.maxLat - s.minLat > serverMaxLatSpan ||
          s.maxLon - s.minLon > serverMaxLonSpan)) {
    return 'Bounds are too large.';
  }
  return null;
}
