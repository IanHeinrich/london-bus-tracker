import 'dart:async';

import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/tfl_budget.dart';
import 'package:bustracker_server/src/features/line_status/line_status_cache.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/failure_of.dart';
import '../support/fake_clock.dart';
import '../support/fake_line_status_source.dart';
import '../support/recording_log_writer.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given the line status endpoint over a recorded TfL', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;
    late FakeLineStatusSource tfl;

    void useCache({TflBudget? budget}) {
      LineStatusCache.shared = LineStatusCache(
        sourceFor: (_) => tfl,
        clock: clock.call,
        budget: budget,
      );
    }

    setUp(() {
      clock = FakeClock(DateTime.utc(2026, 12, 13, 10));
      resetSharedState(clock: clock);
      tfl = FakeLineStatusSource();
      useCache();
    });

    Future<LineStatuses?> disruptions(List<String> lineIds) =>
        endpoints.lineStatus.disruptions(sessionBuilder, lineIds);

    Future<List<String>> idsOf(List<String> lineIds) async => [
      for (final d in (await disruptions(lineIds))!.disruptions) d.lineId,
    ];

    test('when asked about several lines then only the statuses in force '
        'now that are not Good Service come back, for the lines asked '
        'about', () async {
      final answer = (await disruptions([
        '1',
        '10',
        '25',
        '38',
        '100',
        'n73',
        '73',
        '999',
      ]))!;

      // 10 and 73 are Good Service, 38 is planned for tomorrow, 100 ended
      // yesterday and 999 is unknown.
      expect(
        [for (final d in answer.disruptions) d.lineId],
        [
          '1',
          '25',
          'n73',
        ],
      );
      expect(answer.serverTime, clock.now);
      expect(answer.fetchedAt, clock.now);
      final diverted = answer.disruptions.first;
      expect(diverted.lineName, '1');
      expect(diverted.severity, 'Special Service');
      expect(diverted.diverted, isTrue);
      expect(diverted.reason, contains('route 1 is on diversion'));
      expect(diverted.validFrom, DateTime.utc(2026, 12, 13, 8));
      expect(diverted.validTo, DateTime.utc(2026, 12, 15, 5));
      final delays = answer.disruptions[1];
      expect(delays.severity, 'Severe Delays');
      expect(delays.diverted, isFalse);
      expect(delays.validTo, DateTime.utc(2026, 12, 13, 12));
      final open = answer.disruptions.last;
      expect(open.lineName, 'N73');
      expect(open.validFrom, isNull);
      expect(open.validTo, isNull);
    });

    test('when time passes then a planned status comes into force and an '
        'ended one drops out', () async {
      expect(await idsOf(['25', '38']), ['25']);

      clock.advance(const Duration(hours: 2, minutes: 30));
      expect(await idsOf(['25', '38']), isEmpty);

      clock.now = DateTime.utc(2026, 12, 14, 22);
      expect(await idsOf(['25', '38']), ['38']);
    });

    /// Makes line 1's status end at 10:02, though TfL says it is in force
    /// now.
    void endLineOneSoon() {
      for (final line in tfl.body) {
        if (line['id'] != '1') continue;
        final status =
            (line['lineStatuses']! as List).single as Map<String, Object?>;
        final period =
            (status['validityPeriods']! as List).single as Map<String, Object?>;
        period['toDate'] = '2026-12-13T10:02:00Z';
        period['isNow'] = true;
      }
    }

    test('when a status TfL called in force has ended then it is not served, '
        'from a fresh answer or from one held after TfL failed', () async {
      endLineOneSoon();
      expect(await idsOf(['1']), ['1']);

      clock.advance(const Duration(minutes: 1, seconds: 59));
      expect(await idsOf(['1']), ['1']);
      clock.advance(const Duration(seconds: 1));
      expect(await idsOf(['1']), isEmpty);
      expect(tfl.requests, 1);

      clock.advance(const Duration(minutes: 4));
      tfl.failing = true;
      final held = (await disruptions(['1']))!;

      expect(tfl.requests, 2);
      expect(held.fetchedAt, DateTime.utc(2026, 12, 13, 10));
      expect(held.disruptions, isEmpty);
    });

    test('when no line is asked about then nothing is returned and TfL is '
        'not asked', () async {
      final none = (await disruptions([]))!;
      final blank = (await disruptions(['  ', '']))!;

      expect(none.disruptions, isEmpty);
      expect(blank.disruptions, isEmpty);
      expect(tfl.requests, 0);
    });

    test(
      'when the line id is in other case or has spaces then it matches',
      () async {
        expect(await idsOf(['N73']), ['n73']);
        expect(await idsOf(['  N73 ']), ['n73']);
        expect(await idsOf(['n73', 'N73']), ['n73']);
      },
    );

    test('when asked again within five minutes then TfL is not asked '
        'again, for any lines, and after five minutes it is', () async {
      await disruptions(['1']);
      clock.advance(const Duration(minutes: 4, seconds: 59));
      final within = (await disruptions(['n73']))!;

      expect(tfl.requests, 1);
      expect(within.fetchedAt, DateTime.utc(2026, 12, 13, 10));

      clock.advance(const Duration(seconds: 1));
      tfl.body.removeWhere((line) => line['id'] == 'n73');
      final after = (await disruptions(['n73']))!;

      expect(tfl.requests, 2);
      expect(after.disruptions, isEmpty);
      expect(after.fetchedAt, clock.now);
    });

    test('when callers ask at once then one request serves them all', () async {
      final gate = tfl.gate = Completer<void>();

      final calls = [
        disruptions(['1']),
        disruptions(['n73']),
        disruptions(['25']),
      ];
      await Future<void>.delayed(Duration.zero);
      gate.complete();
      final answers = await Future.wait(calls);

      expect(tfl.requests, 1);
      expect(
        [
          for (final a in answers) [for (final d in a!.disruptions) d.lineId],
        ],
        [
          ['1'],
          ['n73'],
          ['25'],
        ],
      );
    });

    test('when TfL fails then the answer held is served for 30 minutes, '
        'asking again only once a minute has passed, and then there is '
        'none', () async {
      final start = clock.now;
      await disruptions(['1']);
      tfl.failing = true;

      clock.advance(const Duration(minutes: 6));
      final first = (await disruptions(['1']))!;
      expect(first.fetchedAt, start);
      expect(first.serverTime, clock.now);
      expect(tfl.requests, 2);

      clock.advance(const Duration(seconds: 59));
      await disruptions(['1']);
      expect(tfl.requests, 2);

      clock.advance(const Duration(seconds: 1));
      expect((await disruptions(['1']))!.fetchedAt, start);
      expect(tfl.requests, 3);

      clock.now = start.add(const Duration(minutes: 30));
      expect(await disruptions(['1']), isNull);

      tfl.failing = false;
      clock.advance(const Duration(minutes: 1));
      expect(await idsOf(['1']), ['1']);
    });

    test(
      'when TfL fails and nothing is held then the answer is null',
      () async {
        tfl.failing = true;

        expect(await disruptions(['1']), isNull);
        expect(await disruptions(['1']), isNull);
        expect(tfl.requests, 1);
      },
    );

    test(
      'when the TfL budget refuses then the answer held is served and '
      'TfL is not asked, and when nothing is held the answer is null',
      () async {
        // One request, refilled far too slowly to matter here.
        useCache(
          budget: TflBudget(
            clock: clock.call,
            capacity: 1,
            perMinute: 0.01,
            batchReserve: 0,
          ),
        );
        final start = clock.now;
        await disruptions(['1']);

        clock.advance(const Duration(minutes: 10));
        final held = (await disruptions(['1']))!;

        expect(held.fetchedAt, start);
        expect(held.disruptions, hasLength(1));
        expect(tfl.requests, 1);

        clock.advance(const Duration(minutes: 21));
        expect(await disruptions(['1']), isNull);
        expect(tfl.requests, 1);
      },
    );

    test(
      'when the TfL budget refuses then it is asked again only once ten '
      'seconds have passed, so waiting callers add no batch demand',
      () async {
        final budget = TflBudget(
          clock: clock.call,
          capacity: 1,
          perMinute: 0.01,
          batchReserve: 0,
        )..tryTake(TflDemand.rider);
        useCache(budget: budget);

        for (var i = 0; i < 10; i++) {
          expect(await disruptions(['1']), isNull);
          clock.advance(const Duration(milliseconds: 999));
        }
        expect(budget.batchAskedInLastMinute(), 1);

        clock.advance(const Duration(seconds: 1));
        expect(await disruptions(['1']), isNull);
        expect(budget.batchAskedInLastMinute(), 2);
        expect(tfl.requests, 0);
      },
    );

    test('when asked about more than 30 lines then only the first 30 '
        'count', () async {
      final ids = [for (var i = 200; i < 229; i++) '$i'];

      expect(await idsOf([...ids, 'n73', '25']), ['n73']);
      expect(await idsOf([...ids, '25', 'n73']), ['25']);
    });

    test('when a reason is long then it is cut to 1000 characters, and a '
        'shorter one is sent whole', () async {
      final long = 'Buses are diverted. ${'x' * 1500}';
      for (final line in tfl.body) {
        if (line['id'] != '25') continue;
        final status =
            ((line['lineStatuses']! as List).single as Map<String, Object?>);
        status['reason'] = long;
      }

      final answer = (await disruptions(['25', 'n73']))!;
      final cut = answer.disruptions.first.reason!;

      expect(cut, hasLength(1000));
      expect(cut, startsWith('Buses are diverted. xxx'));
      expect(cut, endsWith('x…'));
      expect(answer.disruptions.first.diverted, isTrue);
      expect(answer.disruptions.last.reason, hasLength(lessThan(1000)));
    });

    test('when a client spends its allowance then calls are refused, even '
        'for held answers, and other clients are not held up', () async {
      var from = const ClientAddress(clientIp: '203.0.113.5');
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => from,
      );
      for (var i = 0; i < Limits.calls.burst; i++) {
        await disruptions(['1']);
      }

      final refusal = await failureOf<RateLimitedException>(
        disruptions(['1']),
      );

      expect(refusal, isNotNull);
      expect(tfl.requests, 1);

      from = const ClientAddress(clientIp: '203.0.113.6');
      expect(await idsOf(['1']), ['1']);
    });
  });
}
