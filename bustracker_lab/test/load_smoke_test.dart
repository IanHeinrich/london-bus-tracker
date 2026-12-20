import 'dart:async';

import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

/// A stand-in for the server, the boundary the load test talks through:
/// at most [maxStreams] streams, each a snapshot then a delta on a timer;
/// two Nearby stops for everyone; and every call answered at once.
class _FakeServer implements LoadTransport {
  _FakeServer({required this.maxStreams});

  final int maxStreams;
  int open = 0;
  final Set<String> callers = {};

  @override
  Future<T> call<T>(
    String clientIp,
    String endpoint,
    String method,
    Map<String, dynamic> args,
  ) async {
    callers.add(clientIp);
    final now = DateTime.now().toUtc();
    final Object answer = switch ('$endpoint.$method') {
      'network.stopSummaries' => [
        for (final id in ['490000001A', '490000002B'])
          StopSummary(
            stop: BusStop(
              naptanId: id,
              name: id,
              lat: 51.5,
              lon: -0.1,
              updatedAt: now,
            ),
            lineNames: const [],
          ),
      ],
      'network.stopsInBounds' => StopsInBounds(
        stops: const [],
        truncated: false,
      ),
      'arrivals.atStop' => StopArrivals(
        serverTime: now,
        naptanId: args['naptanId'] as String,
        predictionsAt: now,
        arrivals: const [],
      ),
      'arrivals.nearbyArrivals' => NearbyArrivals(
        stops: const [],
        refreshSeconds: 0,
      ),
      'search.search' => SearchResults(lines: const [], stops: const []),
      _ => throw StateError('unexpected $endpoint.$method'),
    };
    return answer as T;
  }

  @override
  Stream<LiveUpdate> subscribe(
    String clientIp,
    Stream<LiveSubscription> subscriptions,
  ) {
    final out = StreamController<LiveUpdate>();
    if (open >= maxStreams) {
      out.addError(TooManyStreamsException(message: 'full'));
      unawaited(out.close());
      return out.stream;
    }
    open++;
    LiveUpdate update({required bool snapshot}) => LiveUpdate(
      serverTime: DateTime.now().toUtc(),
      isSnapshot: snapshot,
      vehicles: const [],
      removed: const [],
      truncated: false,
    );
    final sub = subscriptions.listen((_) => out.add(update(snapshot: true)));
    final ticker = Timer.periodic(
      const Duration(milliseconds: 40),
      (_) => out.add(update(snapshot: false)),
    );
    out.onCancel = () {
      open--;
      ticker.cancel();
      return sub.cancel();
    };
    return out.stream;
  }

  @override
  Future<void> close() async {}
}

void main() {
  test('runLoad steps up, counts refused streams by type and times calls, '
      'each client from its own address', () async {
    final server = _FakeServer(maxStreams: 4);
    final lines = <String>[];

    final results = await runLoad(
      transport: server,
      plan: const LoadPlan(
        steps: [3, 5],
        hold: Duration(milliseconds: 400),
        ramp: Duration(milliseconds: 50),
        pollEvery: Duration(milliseconds: 100),
        searchEvery: Duration(milliseconds: 150),
        retryAfter: Duration(seconds: 10),
      ),
      log: lines.add,
    );

    expect(results.map((r) => r.clients), [3, 5]);
    expect(results[0].metrics.streamsOpened, 3);
    expect(results[1].metrics.streamsOpened, 1);
    expect(results[1].metrics.openAtEnd, 4);
    expect(results[1].metrics.streamFailures, {'TooManyStreamsException': 1});
    expect(results[1].metrics.deltaLatencyMs, isNotEmpty);
    expect(results[1].metrics.callMs['arrivals.nearbyArrivals'], isNotEmpty);
    expect(results[1].metrics.callErrors, isEmpty);
    expect(server.callers, hasLength(5));
    expect(server.open, 0, reason: 'every stream is closed at the end');
    final report = loadReport(results);
    expect(report, contains('| 5 | 4 | 1 | 1 | 0 |'));
  });
}
