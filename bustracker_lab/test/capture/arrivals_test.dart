import 'dart:io';

import 'package:test/test.dart';

import '../support/capture_harness.dart';
import '../support/fixtures.dart';

void main() {
  final start = DateTime.utc(2026, 12, 7, 10);

  group('every bus line', () {
    test('records arrivals for every bus line, 20 lines a request, spread '
        'across the minute', () async {
      final ids = [for (var i = 1; i <= 45; i++) '$i'];
      final h = Harness(
        start,
        answers: {Feed.busLines: (_, _) => ok(busLinesJson(ids))},
      );

      await h.run(duration: '61s', lines: null);

      expect(h.http[Feed.busLines], hasLength(1));
      expect(
        h.http[Feed.busLines].single.$2.queryParameters['app_key'],
        tflKey,
      );
      expect(h.seconds(Feed.arrivals, start), [0, 20, 40, 60]);
      expect(h.http[Feed.arrivals].map((r) => r.$2.path), [
        '/Line/${ids.sublist(0, 20).join(',')}/Arrivals',
        '/Line/${ids.sublist(20, 40).join(',')}/Arrivals',
        '/Line/${ids.sublist(40).join(',')}/Arrivals',
        '/Line/${ids.sublist(0, 20).join(',')}/Arrivals',
      ]);
      expect(h.info.first, contains('TfL arrivals for every bus line'));
      expect(h.info, contains(endsWith(' 45 bus lines')));
      // The same two predictions in every answer, written once.
      expect(h.records('arrivals-2026-12-07T10.ndjson.gz'), hasLength(2));
      expect(h.manifest.single, containsPair('tflOk', 4));
      expect(
        h.manifest.single['sources'],
        containsPair('bus-lines', {
          'ok': 1,
          'failed': 0,
          'records': 45,
          'skipped': 0,
        }),
      );
    });

    test('retries the line list with backoff and records no arrivals until '
        'it has one', () async {
      final h = Harness(
        start,
        answers: {
          Feed.busLines: (_, call) => switch (call) {
            0 => status(503),
            1 => throw const SocketException('Connection reset by peer'),
            _ => ok(readFixture('capture_bus_lines.json')),
          },
        },
      );

      await h.run(duration: '4m', lines: null);

      // 30 s doubled per failure in a row.
      expect(h.seconds(Feed.busLines, start), [0, 60, 180]);
      expect(h.seconds(Feed.arrivals, start), [180]);
      expect(h.http[Feed.arrivals].single.$2.path, '/Line/1,73,n29/Arrivals');
      expect(h.manifest.single['errors'], {
        'bus-lines HTTP 503': 1,
        'bus-lines SocketException': 1,
      });
      expect(
        h.manifest.single['sources'],
        containsPair('bus-lines', {
          'ok': 1,
          'failed': 2,
          'records': 3,
          'skipped': 0,
        }),
      );
    });

    test('refreshes the line list daily and keeps the old one while a '
        'refresh fails', () async {
      final h = Harness(
        start,
        answers: {
          Feed.busLines: (_, call) => switch (call) {
            0 => ok(busLinesJson(['1', '73'])),
            1 => status(503),
            _ => ok(busLinesJson(['1', '73', 'n29'])),
          },
        },
      );

      await h.run(
        duration: '1501m',
        lines: null,
        arguments: [
          '--bods-interval',
          '1h',
          '--tfl-interval',
          '1h',
          '--tfl-status-interval',
          '1h',
        ],
      );

      expect(h.seconds(Feed.busLines, start), [0, 86400, 86460]);
      final paths = [for (final (_, url) in h.http[Feed.arrivals]) url.path];
      expect(paths, hasLength(26));
      expect(paths.take(25), everyElement('/Line/1,73/Arrivals'));
      expect(paths.last, '/Line/1,73,n29/Arrivals');
      expect(h.info, contains(endsWith(' 3 bus lines (1 new, 0 gone)')));
    });
  });

  group('arrivals pacing', () {
    final ids = [for (var i = 1; i <= 45; i++) '$i'];

    test('catches up after a slow request no faster than half the gap '
        'between requests', () async {
      late final Harness h;
      h = Harness(
        start,
        answers: {
          Feed.busLines: (_, _) => ok(busLinesJson(ids)),
          Feed.arrivals: (_, call) {
            if (call == 0) h.now = h.now.add(const Duration(seconds: 50));
            return ok(arrivalsJson);
          },
        },
      );

      await h.run(duration: '141s', lines: null);

      // Slots at 0, 20 and 40 s; the first answer takes 50 s, so the rest
      // of the round and the next start go 10 s apart until back on time.
      expect(h.seconds(Feed.arrivals, start), [0, 60, 70, 80, 100, 120, 140]);
    });

    test('backs off after a round whose every request failed, but not after '
        'one with any answer', () async {
      final h = Harness(
        start,
        answers: {
          Feed.busLines: (_, _) => ok(busLinesJson(ids)),
          Feed.arrivals: (_, call) => call < 7 ? status(503) : ok(arrivalsJson),
        },
      );

      await h.run(duration: '421s', lines: null);

      // Rounds at 0 and 120 fail throughout: 60 s doubled, then doubled
      // again. The round at 360 has answers, so the next is 60 s on.
      expect(h.seconds(Feed.arrivals, start), [
        0,
        20,
        40,
        120,
        140,
        160,
        360,
        380,
        400,
        420,
      ]);
      expect(h.manifest.single, containsPair('tflFailed', 7));
      expect(h.manifest.single, containsPair('tflOk', 3));
      expect(h.manifest.single['errors'], {'tfl HTTP 503': 7});
    });
  });
}
