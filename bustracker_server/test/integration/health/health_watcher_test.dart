import 'package:bustracker_server/src/features/health/health_watcher.dart';
import 'package:bustracker_server/src/features/health/tfl_health.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/live/live_pipeline.dart';
import 'package:bustracker_server/src/features/live/live_poller.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:test/test.dart';

import '../support/fake_clock.dart';
import '../support/poll_replay.dart';
import '../support/recording_email_sender.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

const _operator = 'ops@example.com';

const _mb = 1024 * 1024;

/// [poll] as if fetched [by] later, every fix with it.
RecordedPoll _shifted(RecordedPoll poll, Duration by) => RecordedPoll(
  poll.fetched.add(by),
  poll.responseTimestamp.add(by),
  [
    for (final row in poll.rows)
      [
        ...row.take(2),
        DateTime.parse(row[2]!).add(by).toUtc().toIso8601String(),
        ...row.skip(3),
      ],
  ],
);

void main() {
  final logs = recordLogs();

  withServerpod('Given the health watcher', (sessionBuilder, endpoints) {
    final poll = route73Polls().first;
    late FakeClock clock;
    late RecordingEmailSender email;
    late TflBudget budget;
    late TflHealth tfl;
    late int rss;

    HealthWatcher watcher({String? alertEmail = _operator}) => HealthWatcher(
      sender: email,
      alertEmail: alertEmail,
      budget: budget,
      tfl: tfl,
      pipeline: LivePipeline.shared,
      readRss: () => rss,
      clock: clock.call,
    );

    /// Advances the clock a minute and checks, [minutes] times.
    Future<void> everyMinute(
      HealthWatcher watcher,
      int minutes, {
      void Function()? before,
    }) async {
      for (var i = 0; i < minutes; i++) {
        clock.advance(HealthWatcher.interval);
        before?.call();
        await watcher.check(sessionBuilder.build());
      }
    }

    List<String> subjects() => [for (final a in email.alerts) a.subject];

    setUp(() {
      clock = FakeClock(poll.fetched);
      email = RecordingEmailSender();
      budget = TflBudget(clock: clock.call, capacity: 10, perMinute: 0.25);
      tfl = TflHealth(clock: clock.call);
      rss = 100 * _mb;
      resetSharedState(clock: clock, maxStreams: 0);
      logs.records.clear();
    });

    test(
      'when everything is well then no email goes',
      () async {
        final health = watcher();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 90);
        expect(email.alerts, isEmpty);
      },
    );

    test(
      'when the TfL budget stays under a fifth of its burst for five '
      'minutes then one alert goes, and one recovery once it refills',
      () async {
        for (var i = 0; i < 10; i++) {
          budget.tryTake(TflDemand.rider);
        }
        final health = watcher();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 4);
        expect(email.alerts, isEmpty);

        await everyMinute(health, 1);
        expect(subjects(), ['[bustracker] TfL budget low']);
        expect(email.alerts.single.email, _operator);
        expect(email.alerts.single.text, contains('of 10 requests left'));

        await everyMinute(health, 1);
        expect(email.alerts, hasLength(1));

        // 0.25 a minute: back to 2 of 10, a fifth, at minute 8.
        await everyMinute(health, 2);
        expect(subjects(), [
          '[bustracker] TfL budget low',
          '[bustracker] Recovered: TfL budget low',
        ]);
        await everyMinute(health, 30);
        expect(email.alerts, hasLength(2));
      },
    );

    test(
      'when a condition holds for hours then it alerts again only once an '
      'hour has passed',
      () async {
        budget = TflBudget(clock: clock.call, capacity: 10, perMinute: 0);
        for (var i = 0; i < 10; i++) {
          budget.tryTake(TflDemand.rider);
        }
        final health = watcher();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 5);
        expect(email.alerts, hasLength(1));

        await everyMinute(health, 59);
        expect(email.alerts, hasLength(1));

        await everyMinute(health, 1);
        expect(subjects(), [
          '[bustracker] TfL budget low',
          '[bustracker] TfL budget low',
        ]);
      },
    );

    test(
      'when TfL requests fail for five minutes then one alert goes, and one '
      'recovery after a request succeeds',
      () async {
        final health = watcher();
        tfl.noteFailure();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 4, before: tfl.noteFailure);
        expect(email.alerts, isEmpty);

        await everyMinute(health, 3, before: tfl.noteFailure);
        expect(subjects(), ['[bustracker] TfL requests failing']);

        tfl.noteSuccess();
        await everyMinute(health, 3);
        expect(subjects(), [
          '[bustracker] TfL requests failing',
          '[bustracker] Recovered: TfL requests failing',
        ]);
      },
    );

    test(
      'when the process refuses a live stream at its cap then one alert '
      'goes, a second refusal within the hour sends nothing, and the '
      'recovery goes once',
      () async {
        final health = watcher();
        Future<void> refusedStream() => expectLater(
          endpoints.live.subscribe(sessionBuilder, const Stream.empty()).first,
          throwsA(isA<TooManyStreamsException>()),
        );

        await refusedStream();
        await health.check(sessionBuilder.build());
        expect(subjects(), ['[bustracker] Live stream cap hit']);
        expect(email.alerts.single.text, contains('0 of 0 live streams'));

        await everyMinute(health, 1);
        expect(subjects(), [
          '[bustracker] Live stream cap hit',
          '[bustracker] Recovered: Live stream cap hit',
        ]);

        await refusedStream();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 5);
        expect(email.alerts, hasLength(2));
      },
    );

    test(
      'when someone is watching and the BODS feed brings nothing new for '
      'five minutes then one alert goes, and one recovery once fixes come',
      () async {
        final bods = ReplayVehicleSource()..current = poll;
        final poller = replayPoller(bods);
        LivePipeline.shared.demand.hold();
        expect(
          await poller.pollOnce(sessionBuilder.build()),
          PollOutcome.polled,
        );
        final health = watcher();
        await health.check(sessionBuilder.build());

        bods.failure = Exception('BODS is down');
        await everyMinute(health, 5);
        expect(email.alerts, isEmpty);
        await everyMinute(health, 1);
        expect(subjects(), ['[bustracker] BODS feed stale']);

        bods
          ..failure = null
          ..current = _shifted(poll, clock.now.difference(poll.fetched));
        expect(
          await poller.pollOnce(sessionBuilder.build()),
          PollOutcome.polled,
        );
        await health.check(sessionBuilder.build());
        await everyMinute(health, 1);
        expect(subjects(), [
          '[bustracker] BODS feed stale',
          '[bustracker] Recovered: BODS feed stale',
        ]);
      },
    );

    test(
      'when nobody is watching then a feed with nothing new sends nothing',
      () async {
        final health = watcher();
        await health.check(sessionBuilder.build());
        await everyMinute(health, 30);
        expect(email.alerts, isEmpty);
      },
    );

    test(
      'when memory passes 85% of the limit then one alert goes, and one '
      'recovery once it falls',
      () async {
        final health = watcher();
        rss = 400 * _mb;
        await health.check(sessionBuilder.build());
        expect(subjects(), ['[bustracker] Memory near its limit']);
        expect(email.alerts.single.text, contains('400 MB resident of a 448'));

        await everyMinute(health, 10);
        expect(email.alerts, hasLength(1));

        rss = 300 * _mb;
        await everyMinute(health, 3);
        expect(subjects(), [
          '[bustracker] Memory near its limit',
          '[bustracker] Recovered: Memory near its limit',
        ]);
      },
    );

    test(
      'when no alert address is set then an alert is only logged',
      () async {
        final health = watcher(alertEmail: null);
        rss = 400 * _mb;
        await health.check(sessionBuilder.build());
        expect(email.alerts, isEmpty);
        final logged = logs.records.where((r) => r.message == 'Health alert');
        expect(logged, hasLength(1));
        expect(logged.single.severity, LogLevel.warning);
        expect(
          logged.single.payload?['subject'],
          '[bustracker] Memory near its limit',
        );
      },
    );
  });
}
