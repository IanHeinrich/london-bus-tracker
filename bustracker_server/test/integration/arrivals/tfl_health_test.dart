import 'package:bustracker_server/src/features/arrivals/arrivals_cache.dart';
import 'package:bustracker_server/src/features/health/tfl_health.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_prediction_source.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

import '../support/fake_clock.dart';
import '../support/network_seed.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given arrivals over TfL as HTTP sees it', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;
    late List<String> stops;

    /// What TfL answers next: a response, or an error to throw.
    late Object answer;

    setUp(() async {
      clock = FakeClock(DateTime.utc(2026, 12, 12, 18));
      resetSharedState(clock: clock);
      TflHealth.shared = TflHealth(clock: clock.call);
      // The fake is the HTTP client, so every request goes through the
      // real TflClient that records TfL's health.
      ArrivalsCache.shared = ArrivalsCache(
        clock: clock.call,
        sourceFor: (_) => TflPredictionSource(
          TflClient(
            MockClient((_) async {
              final next = answer;
              if (next is http.Response) return next;
              throw next;
            }),
            minInterval: Duration.zero,
          ),
        ),
      );
      await seedNetwork(sessionBuilder.build());
      final route = await endpoints.network.routeStops(
        sessionBuilder,
        '73',
        RouteDirection.outbound,
      );
      stops = [for (final s in route!.stops.take(6)) s.naptanId];
    });

    /// Asks for arrivals at stop [i], whatever the answer.
    Future<void> ask(int i) async {
      try {
        await endpoints.arrivals.atStop(sessionBuilder, stops[i]);
      } on ArrivalsUnavailableException {
        // TfL's failure, as the rider sees it; the health record is what
        // these tests read.
      }
    }

    test('when TfL fails then its health records each failure, and the next '
        'answer clears them', () async {
      answer = http.Response('busy', 503);
      await ask(0);
      final since = clock.now;
      clock.advance(const Duration(seconds: 5));
      answer = http.Response('slow down', 429);
      await ask(1);
      answer = http.ClientException('connection reset');
      await ask(2);

      expect(TflHealth.shared.failures, 3);
      expect(TflHealth.shared.failingSince, since);
      expect(TflHealth.shared.lastFailureAt, clock.now);

      answer = http.Response('[]', 200);
      await ask(3);

      expect(TflHealth.shared.failures, 0);
      expect(TflHealth.shared.failingSince, isNull);
    });

    test('when TfL does not know a stop then that counts as TfL answering, '
        'not failing', () async {
      answer = http.Response('busy', 503);
      await ask(0);
      answer = http.Response('{"message":"not found"}', 404);
      await ask(1);

      expect(TflHealth.shared.failures, 0);
      expect(TflHealth.shared.failingSince, isNull);
    });
  });
}
