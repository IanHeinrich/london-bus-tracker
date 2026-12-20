import 'dart:async';

import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/arrivals_replay.dart';
import '../support/fake_prediction_source.dart';
import '../support/recording_log_writer.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod('Given Nearby arrivals over replayed BODS polls', (
    sessionBuilder,
    endpoints,
  ) {
    final arrivals = ArrivalsReplay(sessionBuilder, endpoints);

    setUp(arrivals.start);

    test(
      'when several stops are asked for at once then each is fetched once, '
      'answers come back in the order asked, and a following single-stop '
      'call is answered without asking TfL',
      () async {
        final stops = await arrivals.knownStops(3);
        for (final (i, stop) in stops.indexed) {
          arrivals.tfl.stops[stop] = [
            arrivals.predict('ARRTEST$i', stop, Duration(minutes: 3 + i)),
          ];
        }
        final asked = [stops[2], stops[0], stops[1], stops[0].toLowerCase()];

        final answers = await arrivals.nearby(asked);

        expect(
          arrivals.tfl.requested,
          unorderedEquals([for (final stop in stops) 'stop:$stop']),
        );
        expect(
          [for (final a in answers) a!.naptanId],
          [
            stops[2],
            stops[0],
            stops[1],
            stops[0],
          ],
        );
        expect(
          [for (final a in answers) a!.arrivals.single.plate],
          [
            'ARRTEST2',
            'ARRTEST0',
            'ARRTEST1',
            'ARRTEST0',
          ],
        );
        for (final answer in answers) {
          expect(answer!.serverTime, arrivals.clock.now);
          expect(answer.predictionsAt, arrivals.clock.now);
        }

        arrivals.clock.advance(const Duration(seconds: 20));
        final single = await arrivals.atStop(stops[1]);

        expect(arrivals.tfl.fetches, 3);
        expect(single.arrivals.single.plate, 'ARRTEST1');
      },
    );

    test(
      'when some of the stops are held fresh then only the others are '
      'fetched, and a stop already being fetched is not fetched again',
      () async {
        final stops = await arrivals.knownStops(3);
        for (final stop in stops) {
          arrivals.tfl.stops[stop] = [
            arrivals.predict('ARRTEST1', stop, const Duration(minutes: 5)),
          ];
        }
        final heldAt = arrivals.clock.now;
        await arrivals.atStop(stops[0]);
        arrivals.clock.advance(const Duration(seconds: 10));
        final gate = arrivals.tfl.gate = Completer<void>();

        final single = arrivals.atStop(stops[1]);
        final batch = arrivals.nearby(stops);
        await pumpEventQueue();
        gate.complete();
        arrivals.tfl.gate = null;
        final answers = await batch;
        await single;

        expect(arrivals.tfl.requested, [
          'stop:${stops[0]}',
          'stop:${stops[1]}',
          'stop:${stops[2]}',
        ]);
        expect(answers[0]!.predictionsAt, heldAt);
        expect(answers[1]!.predictionsAt, arrivals.clock.now);
        expect(answers[2]!.predictionsAt, arrivals.clock.now);
        for (final answer in answers) {
          expect(answer!.arrivals.single.plate, 'ARRTEST1');
        }
      },
    );

    test(
      'when stops in a batch are not in the network then they come back '
      'empty in their places and TfL is not asked about them',
      () async {
        final stops = await arrivals.knownStops(1);

        final none = await arrivals.nearby([unknownStop, ' arrtest0001x ']);
        final mixed = await arrivals.nearby([unknownStop, stops.single]);
        final empty = await arrivals.nearby([]);

        expect(
          [for (final a in none) a!.naptanId],
          [
            unknownStop,
            'ARRTEST0001X',
          ],
        );
        for (final answer in [...none, mixed.first]) {
          expect(answer!.arrivals, isEmpty);
          expect(answer.serverTime, arrivals.clock.now);
        }
        expect(mixed.last!.naptanId, stops.single);
        expect(empty, isEmpty);
        expect(arrivals.tfl.requested, ['stop:${stops.single}']);
      },
    );

    test(
      'when more than 12 stops are asked for at once then the call is '
      'refused and TfL is not asked',
      () async {
        final stops = await arrivals.knownStops(13);
        expect(stops, hasLength(13));

        await expectLater(
          arrivals.nearby(stops),
          throwsA(isA<InvalidBoundsException>()),
        );
        expect(arrivals.tfl.fetches, 0);

        await arrivals.nearby(stops.take(12).toList());
        expect(arrivals.tfl.fetches, 12);
      },
    );

    test(
      'when TfL fails during a batch then a stop held under two minutes is '
      'served its last answer, one not held is marked unavailable, and the '
      'batch itself still answers',
      () async {
        final stops = await arrivals.knownStops(2);
        final fetchedAt = arrivals.clock.now;
        arrivals.tfl.stops[stops[0]] = [
          arrivals.predict('ARRTEST1', stops[0], const Duration(minutes: 20)),
        ];
        await arrivals.atStop(stops[0]);

        arrivals.tfl.failure = tflFailure();
        arrivals.clock.advance(const Duration(seconds: 60));
        final answers = await arrivals.nearby([
          stops[1],
          stops[0],
          unknownStop,
        ]);

        expect(
          arrivals.tfl.requested,
          unorderedEquals([
            'stop:${stops[0]}',
            'stop:${stops[0]}',
            'stop:${stops[1]}',
          ]),
        );
        expect(answers[0], isNull);
        expect(answers[1]!.predictionsAt, fetchedAt);
        expect(answers[1]!.serverTime, arrivals.clock.now);
        expect(answers[1]!.arrivals.single.plate, 'ARRTEST1');
        expect(answers[2]!.arrivals, isEmpty);

        arrivals.clock.now = fetchedAt.add(const Duration(minutes: 2));
        final later = await arrivals.nearby([stops[0], stops[1]]);
        expect(later, [isNull, isNull]);
      },
    );
  });
}
