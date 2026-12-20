import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import '../support/capture_harness.dart';
import '../support/fixtures.dart';

void main() {
  final start = DateTime.utc(2026, 12, 7, 10);

  group('route snapshots', () {
    void writeState(Harness h, String text) =>
        File('${h.out.path}/$routeSnapshotStateName').writeAsStringSync(text);

    test('asks for every bus line both ways one request every 3s, retries a '
        'failure later and gives up after three tries', () async {
      final h = Harness(
        start,
        routeSnapshots: true,
        answers: {
          Feed.routes: (url, call) {
            if (url.path == '/Line/n29/Route/Sequence/inbound') {
              return status(404);
            }
            return call == 1 ? status(503) : routeOk(url, 0);
          },
        },
      );

      await h.run(duration: '10m');

      // 3 s apart, doubled after each failure in a row, and none started
      // within 10 s of a BODS poll (every 15 s).
      expect(h.seconds(Feed.routes, start), [0, 3, 15, 18, 30, 45, 48, 60, 75]);
      expect(h.http[Feed.routes].map((r) => r.$2.path), [
        '/Line/1/Route/Sequence/inbound',
        '/Line/1/Route/Sequence/outbound',
        '/Line/73/Route/Sequence/inbound',
        '/Line/73/Route/Sequence/outbound',
        '/Line/n29/Route/Sequence/inbound',
        '/Line/n29/Route/Sequence/outbound',
        '/Line/1/Route/Sequence/outbound',
        '/Line/n29/Route/Sequence/inbound',
        '/Line/n29/Route/Sequence/inbound',
      ]);
      expect(
        h.http[Feed.routes].map((r) => r.$2.queryParameters['app_key']),
        everyElement(tflKey),
      );
      expect(h.http[Feed.arrivals], isEmpty);

      final routes = h.records('routes-2026-12-07T10.ndjson.gz');
      expect(routes.map((r) => '${r['line']} ${r['direction']}'), [
        '1 inbound',
        '73 inbound',
        '73 outbound',
        'n29 outbound',
        '1 outbound',
      ]);
      expect(routes.first, {
        'poll': '2026-12-07T10:00:00.000Z',
        'line': '1',
        'direction': 'inbound',
        'body': jsonDecode(readFixture('line73_seq_inbound.json')),
      });
      expect(
        routes.last['body'],
        jsonDecode(readFixture('line73_seq_outbound.json')),
      );
      expect(routes.last['poll'], '2026-12-07T10:00:48.000Z');

      expect(
        h.manifest.single['sources'],
        containsPair('routes', {
          'ok': 5,
          'failed': 4,
          'records': 5,
          'skipped': 0,
        }),
      );
      expect(h.manifest.single['errors'], {
        'routes HTTP 503': 1,
        'routes HTTP 404': 3,
      });
      expect(h.warn.where((l) => l.contains('routes: HTTP 404')), hasLength(1));
      expect(
        h.info,
        contains(
          endsWith(
            'route snapshot done: 5 of 6 route sequences, gave up on 1; '
            'next at 2026-12-14T10:00:00.000Z',
          ),
        ),
      );
    });

    test('takes none while the last finished snapshot began under a week '
        'ago', () async {
      final h = Harness(start, routeSnapshots: true);
      writeState(h, '{"start":"2026-12-07T09:00:00.000Z"}');

      await h.run(duration: '10m');

      expect(h.http[Feed.routes], isEmpty);
      expect(h.info.first, contains('next at 2026-12-14T09:00:00.000Z'));
    });

    test('takes one when it is due, whatever newer routes files say, and '
        'records when it began and finished', () async {
      final h = Harness(DateTime.utc(2026, 12, 8, 9, 58), routeSnapshots: true);
      writeState(
        h,
        '{"start":"2026-12-01T10:00:00.000Z",'
        '"completed":"2026-12-01T10:55:00.000Z"}',
      );
      File(
        '${h.out.path}/routes-2026-12-08T09.ndjson.gz',
      ).writeAsBytesSync(gzip.encode(utf8.encode('{}\n')));

      await h.run(duration: '3m');

      expect(h.info.first, contains('next at 2026-12-08T10:00:00.000Z'));
      expect(h.http[Feed.routes], hasLength(6));
      expect(h.http[Feed.routes].first.$1, DateTime.utc(2026, 12, 8, 10));
      expect(h.records('routes-2026-12-08T10.ndjson.gz'), hasLength(6));
      expect(
        jsonDecode(
          File('${h.out.path}/$routeSnapshotStateName').readAsStringSync(),
        ),
        {
          'start': '2026-12-08T10:00:00.000Z',
          'completed': '2026-12-08T10:00:33.000Z',
        },
      );
      expect(h.fileNames, isNot(contains('$routeSnapshotStateName.tmp')));
    });

    test('takes one when the state is unreadable', () async {
      final h = Harness(start, routeSnapshots: true);
      writeState(h, '{"start":');

      await h.run(duration: '1m');

      expect(h.http[Feed.routes], hasLength(6));
      expect(
        h.warn,
        contains(
          contains(
            'routes: ignoring an unreadable routes-snapshot.json: '
            'FormatException',
          ),
        ),
      );
    });

    test('runs a snapshot cut short by a restart again in full on the next '
        'start, and not one that finished', () async {
      late final Harness first;
      first = Harness(
        start,
        routeSnapshots: true,
        answers: {
          Feed.routes: (url, call) {
            if (call == 2) first.stop.complete();
            return routeOk(url, call);
          },
        },
      );
      await first.run();
      expect(first.http[Feed.routes], hasLength(3));
      expect(first.fileNames, isNot(contains(routeSnapshotStateName)));

      final second = Harness(
        start.add(const Duration(minutes: 1)),
        out: first.out,
        routeSnapshots: true,
      );
      await second.run(duration: '1m');
      expect(second.http[Feed.routes].map((r) => r.$2.path), [
        for (final line in ['1', '73', 'n29'])
          for (final direction in ['inbound', 'outbound'])
            '/Line/$line/Route/Sequence/$direction',
      ]);
      expect(second.fileNames, contains(routeSnapshotStateName));

      final third = Harness(
        start.add(const Duration(minutes: 3)),
        out: first.out,
        routeSnapshots: true,
      );
      await third.run(duration: '1m');
      expect(third.http[Feed.routes], isEmpty);
      expect(third.info.first, contains('next at 2026-12-14T10:01:00.000Z'));
    });

    test('never starts a route request within 10s of a BODS poll, so a slow '
        'answer cannot delay it', () async {
      late final Harness h;
      h = Harness(
        start,
        routeSnapshots: true,
        answers: {
          Feed.routes: (url, call) {
            h.now = h.now.add(const Duration(seconds: 8));
            return routeOk(url, call);
          },
        },
      );

      await h.run(duration: '2m');

      expect(h.seconds(Feed.bods, start), [
        for (var s = 0; s < 120; s += 15) s,
      ]);
      expect(h.seconds(Feed.routes, start), [0, 15, 30, 45, 60, 75]);
    });

    test('takes the next snapshot a week after the last began', () async {
      final h = Harness(start, routeSnapshots: true);

      await h.run(
        duration: '10090m',
        arguments: ['--bods-interval', '1h', '--tfl-status-interval', '1h'],
      );

      const week = 7 * 86400;
      expect(h.seconds(Feed.routes, start), [
        for (final base in [0, week]) ...[
          for (var i = 0; i < 6; i++) base + 3 * i,
        ],
      ]);
      expect(h.http[Feed.busLines], hasLength(8));
      expect(
        h.fileNames.where((n) => n.startsWith('routes-2026')),
        ['routes-2026-12-07T10.ndjson.gz', 'routes-2026-12-14T10.ndjson.gz'],
      );
    });
  });
}
