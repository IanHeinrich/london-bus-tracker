import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import '../support/capture_harness.dart';

void main() {
  group('health pings', () {
    for (final (url, query) in [
      (pingUrl, ''),
      ('$pingUrl/', ''),
      ('$pingUrl?rid=run-7', '?rid=run-7'),
      ('$pingUrl/?rid=run-7', '?rid=run-7'),
    ]) {
      test('$url: pings start, then as each hour closes: as it is after '
          'fixes, fail after none', () async {
        final h = Harness(DateTime.utc(2026, 12, 7, 10, 59, 30));
        h.variables['CAPTURE_HEALTHCHECK_URL'] = url;

        // The same SIRI every poll: new fixes only in the first hour.
        await h.run(duration: '61m');

        expect(h.http[Feed.ping].map((r) => '${r.$2}'), [
          '$pingUrl/start$query',
          '$pingUrl$query',
          '$pingUrl/fail$query',
        ]);
        expect(h.manifest.map((m) => m['fixes']), [2, 0, 0]);
        expect(h.info.first, contains('health pings on'));
      });
    }

    for (final (outcome, bods, after) in [
      (
        'success when the hour cut short recorded fixes',
        ok(siriXml),
        [pingUrl],
      ),
      ('nothing when it recorded none', status(503), <String>[]),
    ]) {
      test('on stop, pings $outcome', () async {
        final h = Harness(
          DateTime.utc(2026, 12, 7, 10, 20),
          answers: {Feed.bods: (_, _) => bods},
        );
        h.variables['CAPTURE_HEALTHCHECK_URL'] = pingUrl;

        await h.run(duration: '1m');

        expect(h.http[Feed.ping].map((r) => '${r.$2}'), [
          '$pingUrl/start',
          ...after,
        ]);
      });
    }

    test('a failed ping is logged without its URL and changes nothing '
        'else', () async {
      final h = Harness(
        DateTime.utc(2026, 12, 7, 10, 59, 30),
        answers: {
          Feed.ping: (url, call) => call == 0
              ? throw HttpException('Connection refused', uri: url)
              : CaptureResponse(503, utf8.encode('$url')),
        },
      );
      h.variables['CAPTURE_HEALTHCHECK_URL'] = pingUrl;

      await h.run(duration: '61m', lines: '73');

      expect(h.http[Feed.ping], hasLength(3));
      expect(
        h.warn,
        containsAll([
          endsWith('healthcheck: start ping failed: HttpException'),
          endsWith('healthcheck: ping failed: HTTP 503'),
          endsWith('healthcheck: fail ping failed: HTTP 503'),
        ]),
      );
      expect(h.http[Feed.bods], hasLength(61 * 4));
      expect(h.http[Feed.arrivals], hasLength(61));
      expect(
        h.manifest.expand((m) => (m['errors'] as Map<String, dynamic>).keys),
        everyElement(isNot(contains('health'))),
      );
    });
  });
}
