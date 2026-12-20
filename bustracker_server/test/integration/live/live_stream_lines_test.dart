import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:test/test.dart';

import '../support/boxes.dart';
import '../support/live_replay.dart';
import '../support/recording_log_writer.dart';
import '../support/replay_vehicle_source.dart';
import '../test_tools/serverpod_test_tools.dart';

void main() {
  recordLogs();

  withServerpod(
    'Given the live stream filtered by line over replayed BODS polls',
    (
      sessionBuilder,
      endpoints,
    ) {
      final live = LiveReplay(sessionBuilder, endpoints);

      setUp(live.start);

      test(
        'when a line is given then only its buses come, and the followed bus '
        'comes wherever it is',
        () async {
          await live.replay(10);
          final app = live.open()..subscribe(route73Box, lineId: '38');
          final line38 = await app.next();

          app.subscribe(croydonBox, focusedPlate: 'LTZ1536');
          final followed = await app.next();
          app.subscribe(route73Box, lineId: '38', focusedPlate: 'LTZ1536');
          final both = await app.next();

          expect(plates(line38.vehicles), {'LTZ1355', 'LTZ1744'});
          expect(plates(followed.vehicles), {'LTZ1536'});
          expect(followed.vehicles.single.lineId, '73');
          expect(plates(both.vehicles), {'LTZ1355', 'LTZ1744', 'LTZ1536'});

          await live.play(live.polls[10]);
          final delta = await app.next();
          expect(
            plates(delta.vehicles),
            everyElement(isIn({'LTZ1355', 'LTZ1744', 'LTZ1536'})),
          );
          expect(delta.removed, isEmpty);
        },
      );

      test(
        'when a set of lines is given then only those lines\' buses come, with '
        'the ids trimmed and lowercased, and a followed bus comes as well',
        () async {
          await live.replay(10);
          final app = live.open()
            ..subscribe(route73Box, lineIds: [' 38 ', '73']);
          final both = await app.next();
          app.subscribe(route73Box, lineIds: ['38', 'N73']);
          final onlyOne = await app.next();
          app.subscribe(route73Box, lineIds: ['38'], focusedPlate: 'LTZ1536');
          final followed = await app.next();

          final lines73And38 = both.vehicles.map((v) => v.lineId).toSet();
          expect(lines73And38, {'38', '73'});
          expect(plates(both.vehicles), contains('LTZ1536'));
          expect(plates(both.vehicles), containsAll(['LTZ1355', 'LTZ1744']));
          expect(plates(onlyOne.vehicles), {'LTZ1355', 'LTZ1744'});
          expect(plates(followed.vehicles), {'LTZ1355', 'LTZ1744', 'LTZ1536'});
        },
      );

      test(
        'when only lineId is given then it works as a set of that one line',
        () async {
          await live.replay(10);
          final app = live.open()..subscribe(route73Box, lineId: ' 38');
          final single = await app.next();
          app.subscribe(route73Box, lineId: '73', lineIds: ['38']);
          final listWins = await app.next();
          app.subscribe(route73Box, lineId: '38', lineIds: []);
          final emptyListFallsBack = await app.next();

          expect(plates(single.vehicles), {'LTZ1355', 'LTZ1744'});
          expect(plates(listWins.vehicles), {'LTZ1355', 'LTZ1744'});
          expect(plates(emptyListFallsBack.vehicles), {'LTZ1355', 'LTZ1744'});
        },
      );

      test(
        'when the box is larger than the limit then it is accepted with a set '
        'of lines and refused without one',
        () async {
          await live.replay(10);
          const wide = (51.0, -1.0, 52.0, 1.0);
          final expected = plates((await live.line('38')).vehicles);
          expect(expected, isNotEmpty);

          final withLines = live.open()..subscribe(wide, lineIds: ['38']);
          final all = await withLines.next();
          final withLineId = live.open()..subscribe(wide, lineId: '38');
          final single = await withLineId.next();
          final without = live.open()..subscribe(wide);
          final emptySet = live.open()..subscribe(wide, lineIds: []);

          expect(all.isSnapshot, isTrue);
          expect(plates(all.vehicles), expected);
          expect(plates(single.vehicles), expected);
          await expectLater(
            without.next(),
            throwsA(isA<InvalidBoundsException>()),
          );
          await expectLater(
            emptySet.next(),
            throwsA(isA<InvalidBoundsException>()),
          );
        },
      );

      test(
        'when the box is invalid then a set of lines does not excuse it',
        () async {
          final app = live.open()
            ..subscribe((51.6, -0.1, 51.5, 0), lineIds: ['73']);

          await expectLater(
            app.next(),
            throwsA(isA<InvalidBoundsException>()),
          );
        },
      );

      test(
        'when more than 20 lines are given then the stream is refused, and 20 '
        'are accepted',
        () async {
          await live.replay(10);
          final twenty = [for (var i = 0; i < 20; i++) 'x$i'];
          final ok = live.open()..subscribe(route73Box, lineIds: twenty);
          expect((await ok.next()).vehicles, isEmpty);

          final tooMany = live.open()
            ..subscribe(route73Box, lineIds: [...twenty, '73']);
          await expectLater(
            tooMany.next(),
            throwsA(isA<InvalidBoundsException>()),
          );
        },
      );

      test(
        'when the set of lines changes then a fresh snapshot replaces the old '
        'one, and a bus whose line left the set is removed in no delta',
        () async {
          await live.replay(10);
          final app = live.open()..subscribe(route73Box, lineIds: ['73']);
          final first = await app.next();
          app.subscribe(route73Box, lineIds: ['38']);
          final second = await app.next();
          app.subscribe(route73Box, lineIds: ['73', '38']);
          final third = await app.next();

          expect(first.vehicles.map((v) => v.lineId).toSet(), {'73'});
          expect(second.isSnapshot, isTrue);
          expect(second.removed, isEmpty);
          expect(plates(second.vehicles), {'LTZ1355', 'LTZ1744'});
          expect(third.isSnapshot, isTrue);
          expect(plates(third.vehicles), {
            ...plates(first.vehicles),
            ...plates(second.vehicles),
          });

          await live.play(live.polls[10]);
          final delta = await app.next();
          expect(delta.isSnapshot, isFalse);
          expect(
            plates(delta.vehicles),
            everyElement(isIn(plates(third.vehicles))),
          );
          expect(delta.removed, isEmpty);
        },
      );

      test(
        'when a bus changes line out of the set then its plate arrives in '
        'removed',
        () async {
          await live.replay(3);
          final app = live.open()..subscribe(route73Box, lineIds: ['73']);
          final first = await app.next();
          final bus = first.vehicles.firstWhere((v) => v.plate == 'LTZ1536');

          // The same bus, one second later, now running route 38.
          await live.play(
            RecordedPoll(
              live.polls[3].fetched,
              live.polls[3].responseTimestamp,
              [
                for (final row in live.polls[3].rows)
                  if (row[0] == 'LTZ1536')
                    [
                      row[0],
                      '38',
                      bus.recordedAt
                          .add(const Duration(seconds: 1))
                          .toIso8601String(),
                      ...row.skip(3),
                    ]
                  else
                    row,
              ],
            ),
          );
          final delta = await app.next();

          expect(delta.isSnapshot, isFalse);
          expect(delta.removed, contains('LTZ1536'));
          expect(plates(delta.vehicles), isNot(contains('LTZ1536')));
        },
      );
    },
  );
}
