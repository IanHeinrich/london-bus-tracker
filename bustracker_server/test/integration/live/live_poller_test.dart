import 'dart:async';

import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:test/test.dart';

import '../support/live_replay.dart';
import '../support/poll_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/until.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  final logs = recordLogs();

  withServerpod('Given the live poller over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final live = LiveReplay(sessionBuilder, endpoints);

    setUp(() async {
      await live.start();
      logs.records.clear();
    });

    test(
      'when nobody has asked for buses within the grace period then no polls '
      'happen, and asking for a line starts them again',
      () async {
        live.bods.current = live.polls.first;
        expect(await live.pollOnce(), PollOutcome.noDemand);
        expect(live.bods.fetches, 0);

        await live.line('73');
        expect(await live.pollOnce(), PollOutcome.polled);
        live.clock.advance(const Duration(minutes: 2));
        expect(await live.pollOnce(), PollOutcome.polled);
        live.clock.advance(const Duration(seconds: 1));
        expect(await live.pollOnce(), PollOutcome.noDemand);
        live.clock.advance(const Duration(minutes: 10));
        expect(await live.pollOnce(), PollOutcome.noDemand);
        expect(live.bods.fetches, 2);

        await live.line('38');
        expect(await live.pollOnce(), PollOutcome.polled);
        expect(live.bods.fetches, 3);
      },
    );

    test(
      'when no BODS key is configured then the poller idles, warns once and '
      'the endpoint still answers',
      () async {
        final keyless = replayPoller(live.bods, apiKey: null);
        live.bods.current = live.polls.first;
        await live.line('73');

        expect(await live.pollOnce(keyless), PollOutcome.noApiKey);
        expect(await live.pollOnce(keyless), PollOutcome.noApiKey);

        expect(live.bods.fetches, 0);
        expect(await live.buses(), isEmpty);
        final warnings = logs.records.where(
          (r) =>
              r.severity == LogLevel.warning &&
              r.message.contains('bodsApiKey'),
        );
        expect(warnings, hasLength(1));
      },
    );

    test(
      'when another instance holds the poll lease then this one does not '
      'poll until the lease expires',
      () async {
        final other = replayPoller(live.bods);
        live.bods.current = live.polls.first;
        await live.line('73');

        expect(await live.pollOnce(), PollOutcome.polled);
        expect(await live.pollOnce(other), PollOutcome.leaseHeldElsewhere);
        live.clock.advance(const Duration(seconds: 15));
        expect(await live.pollOnce(), PollOutcome.polled);
        // Renewed at +15 s, so held until 15 s + the lease duration.
        live.clock.advance(
          LivePoller.defaultLeaseDuration - const Duration(seconds: 1),
        );
        await live.line('73');
        expect(await live.pollOnce(other), PollOutcome.leaseHeldElsewhere);

        live.clock.advance(const Duration(seconds: 2));
        expect(await live.pollOnce(other), PollOutcome.polled);
        expect(await live.pollOnce(), PollOutcome.leaseHeldElsewhere);
        expect(live.bods.fetches, 3);
      },
    );

    group('with the poll loop running', () {
      late List<Duration> waits;
      late List<Completer<void>> gates;
      late LivePoller looping;
      late Future<void> running;

      Future<void> fakeDelay(Duration wait) {
        waits.add(wait);
        final gate = Completer<void>();
        gates.add(gate);
        return gate.future;
      }

      /// Lets the loop's current wait end, [by] later on the clock.
      void endWait({Duration by = LivePoller.defaultInterval}) {
        live.clock.advance(by);
        gates.last.complete();
      }

      setUp(() {
        waits = [];
        gates = [];
        looping = replayPoller(live.bods, delay: fakeDelay);
        running = looping.run(() async => sessionBuilder.build());
      });

      tearDown(() => looping.stop());

      test(
        'when idle then it polls nothing until someone asks for buses, then '
        'polls every interval',
        () async {
          live.bods.current = live.polls.first;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          expect(live.bods.fetches, 0);
          expect(waits, isEmpty);

          await live.line('73');
          await until(() => waits.length == 1);
          expect(live.bods.fetches, 1);
          expect(waits.single, LivePoller.defaultInterval);

          live.bods.current = live.polls[1];
          endWait();
          await until(() => waits.length == 2);
          expect(live.bods.fetches, 2);
          expect(waits.last, LivePoller.defaultInterval);
          expect(
            (await live.line('73')).vehicles,
            isNotEmpty,
          );
        },
      );

      test('when a poll throws then the loop carries on', () async {
        live.bods.current = null; // fetch throws a StateError
        await live.line('73');
        await until(() => waits.length == 1);
        expect(live.bods.fetches, 1);
        expect(
          logs.records.where(
            (r) => r.severity == LogLevel.error && r.exception is StateError,
          ),
          hasLength(1),
        );

        live.bods.current = live.polls.first;
        endWait();
        await until(() => waits.length == 2);
        expect(live.bods.fetches, 2);
        expect(
          (await live.line('73')).vehicles,
          isNotEmpty,
        );
      });

      test(
        'when demand lapses then the loop goes idle until someone asks again',
        () async {
          live.bods.current = live.polls.first;
          await live.line('73');
          await until(() => waits.length == 1);

          endWait(by: const Duration(minutes: 3));
          await Future<void>.delayed(const Duration(milliseconds: 50));
          expect(live.bods.fetches, 1);
          expect(waits, hasLength(1));

          await live.line('73');
          await until(() => waits.length == 2);
          expect(live.bods.fetches, 2);
        },
      );

      test(
        'when stopped then the loop ends and releases the lease, so another '
        'instance polls at once',
        () async {
          live.bods.current = live.polls.first;
          await live.line('73');
          await until(() => waits.length == 1);
          expect(await live.pollOnce(), PollOutcome.leaseHeldElsewhere);

          await looping.stop().timeout(const Duration(seconds: 10));
          await running.timeout(const Duration(seconds: 10));

          expect(await live.pollOnce(), PollOutcome.polled);
          expect(live.bods.fetches, 2);
        },
      );
    });
  });
}
