import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/network/network_refresh_future_call.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/fake_clock.dart';
import '../support/fake_network_source.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  final logs = recordLogs();

  withServerpod('Given the nightly network refresh behind the TfL budget', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;

    /// Every wait the budget asked for, in order. Each one moves the fake
    /// clock on by its length.
    late List<Duration> waits;

    setUp(() {
      clock = FakeClock(DateTime.utc(2026, 12, 12, 3));
      waits = [];
      logs.records.clear();
    });

    /// A budget of [capacity] at once, refilled at [perMinute], with 30 %
    /// kept back for riders, from which riders have already taken
    /// [taken].
    TflBudget budget({
      required int capacity,
      required double perMinute,
      int taken = 0,
    }) {
      final budget = TflBudget(
        clock: clock.call,
        delay: (wait) async {
          waits.add(wait);
          clock.advance(wait);
        },
        capacity: capacity,
        perMinute: perMinute,
        batchReserve: 0.3,
      );
      for (var i = 0; i < taken; i++) {
        expect(budget.tryTake(TflDemand.rider), isTrue);
      }
      return budget;
    }

    Future<bool> line73Stored() async =>
        await BusLine.db.findFirstRow(
          sessionBuilder.build(),
          where: (t) => t.lineId.equals('73'),
        ) !=
        null;

    bool logged(String message) =>
        logs.records.any((r) => r.message == message);

    test('when riders have spent the budget then the refresh waits for it '
        'to refill above the reserve, then finishes', () async {
      // Empty, one back a second, three kept for riders.
      final tfl = budget(capacity: 10, perMinute: 60, taken: 10);

      await runNetworkRefresh(
        sessionBuilder.build(),
        source: FakeNetworkSource(),
        budget: tfl,
      );

      // A line list and two route sequences: the first waits for four
      // tokens, each after it for one more.
      expect(waits, const [
        Duration(seconds: 4),
        Duration(seconds: 1),
        Duration(seconds: 1),
      ]);
      expect(await line73Stored(), isTrue);
      expect(logged('Network refresh finished'), isTrue);
    });

    test('when riders hold the budget at its reserve then the refresh takes '
        'from the reserve after waiting its patience', () async {
      // Never refilled, and down to the reserve.
      final tfl = budget(capacity: 10, perMinute: 0, taken: 7);

      await runNetworkRefresh(
        sessionBuilder.build(),
        source: FakeNetworkSource(),
        budget: tfl,
      );

      expect(waits, List.filled(3, tfl.backgroundPatience));
      expect(await line73Stored(), isTrue);
      expect(logged('Network refresh finished'), isTrue);
    });

    test('when no token can come before the deadline then the refresh fails '
        'and is logged, and the next run starts afresh', () async {
      final spent = budget(capacity: 10, perMinute: 0, taken: 10);

      await runNetworkRefresh(
        sessionBuilder.build(),
        source: FakeNetworkSource(),
        budget: spent,
        deadline: const Duration(minutes: 1),
      );

      expect(waits, [spent.backgroundPatience]);
      expect(logged('Network refresh failed'), isTrue);
      expect(await line73Stored(), isFalse);

      await runNetworkRefresh(
        sessionBuilder.build(),
        source: FakeNetworkSource(),
        budget: budget(capacity: 10, perMinute: 60),
      );

      expect(await line73Stored(), isTrue);
      expect(logged('Network refresh finished'), isTrue);
    });
  });
}
