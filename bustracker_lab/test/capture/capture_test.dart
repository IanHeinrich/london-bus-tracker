import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import '../support/capture_harness.dart';

void main() {
  final start = DateTime.utc(2026, 12, 7, 10);

  test('writes a fix only when its (vehicle, recorded time) is new, and a '
      'prediction only when it changes', () async {
    final h = Harness(
      start,
      answers: {
        Feed.bods: (_, call) =>
            ok(call < 2 ? siriXml : siriWith('2026-12-06T09:48:40+00:00')),
      },
    );

    final status = await h.run(
      duration: '45s',
      lines: '73,25',
      arguments: ['--tfl-interval', '30s'],
    );

    expect(status, 0);
    expect(h.seconds(Feed.bods, start), [0, 15, 30]);
    expect(h.seconds(Feed.arrivals, start), [0, 30]);
    expect(h.http[Feed.arrivals].first.$2.path, '/Line/73,25/Arrivals');
    expect(h.fileNames, [
      'arrivals-2026-12-07T10.ndjson.gz',
      'fixes-2026-12-07T10.ndjson.gz',
      'manifest.ndjson',
    ]);

    final fixes = h.records('fixes-2026-12-07T10.ndjson.gz');
    expect(fixes.map((f) => '${f['vehicle']} ${f['recordedAt']}'), [
      'LV23DJF 2026-12-06T09:48:15+00:00',
      'LTZ1014 2026-12-05T23:00:06+00:00',
      'LV23DJF 2026-12-06T09:48:40+00:00',
    ]);
    expect(fixes.first, {
      'poll': '2026-12-07T10:00:00.000Z',
      'responseTs': '2026-12-06T09:48:24.115+00:00',
      'vehicle': 'LV23DJF',
      'line': '83',
      'lineRef': '405',
      'direction': '2',
      'operator': 'TFLO',
      'lat': 51.563909,
      'lon': -0.278516,
      'bearing': 45,
      'recordedAt': '2026-12-06T09:48:15+00:00',
      'journey': '116772',
      'origin': '490003268E1',
      'originName': "Alperton Sainsbury's",
      'originDeparture': '2026-12-06T09:34:00+00:00',
      'destination': '490000087GH',
      'destinationName': 'Golders Green Station',
    });
    expect(fixes[1].containsKey('destination'), isFalse);
    expect(fixes[2]['poll'], '2026-12-07T10:00:30.000Z');

    final arrivals = h.records('arrivals-2026-12-07T10.ndjson.gz');
    expect(arrivals, hasLength(2));
    expect(arrivals.first, {
      'poll': '2026-12-07T10:00:00.000Z',
      'vehicle': 'LTZ1352',
      'naptan': '490010085N1',
      'line': '10',
      'direction': 'inbound',
      'trip': '342000',
      'expected': '2026-12-06T09:37:34Z',
      'timeToStation': 717,
      'timestamp': '2026-12-06T09:25:37.214076Z',
      'read': '2026-12-06T09:25:36.279Z',
      'destination': 'Newington Green',
    });

    final hour = h.manifest.single;
    expect(hour, containsPair('hour', '2026-12-07T10:00:00.000Z'));
    expect(hour, containsPair('bodsOk', 3));
    expect(hour, containsPair('tflOk', 2));
    expect(hour, containsPair('fixes', 3));
    expect(hour, containsPair('vehiclesSeen', 2));
    expect(hour, containsPair('arrivals', 2));
    // One SIRI vehicle without a VehicleRef per poll, one TfL row without
    // a vehicleId per request.
    expect(hour, containsPair('skippedRows', 5));
    expect(hour, containsPair('freeBytes', 40 * gigabyte));
  });

  test(
    'rotates files on the UTC hour and closes each with a stats line',
    () async {
      final h = Harness(
        DateTime.utc(2026, 12, 7, 10, 59, 30),
        answers: {
          Feed.bods: (_, call) => ok(siriWith('2026-12-07T10:5$call:00+00:00')),
        },
      );

      expect(await h.run(duration: '60s'), 0);

      expect(h.fileNames, [
        'fixes-2026-12-07T10.ndjson.gz',
        'fixes-2026-12-07T11.ndjson.gz',
        'manifest.ndjson',
      ]);
      expect(h.records('fixes-2026-12-07T10.ndjson.gz'), hasLength(3));
      expect(
        h.records('fixes-2026-12-07T11.ndjson.gz').map((f) => f['poll']),
        ['2026-12-07T11:00:00.000Z', '2026-12-07T11:00:15.000Z'],
      );
      expect(h.manifest.map((m) => m['hour']), [
        '2026-12-07T10:00:00.000Z',
        '2026-12-07T11:00:00.000Z',
      ]);
      expect(h.manifest.map((m) => m['files']), [
        ['fixes-2026-12-07T10.ndjson.gz'],
        ['fixes-2026-12-07T11.ndjson.gz'],
      ]);
      expect(h.manifest.map((m) => m['bodsOk']), [2, 2]);
    },
  );

  test('backs off after errors, then recovers and records again', () async {
    final h = Harness(
      start,
      answers: {
        Feed.bods: (_, call) => switch (call) {
          0 => CaptureResponse(503, utf8.encode('busy')),
          1 => throw const SocketException('Connection reset by peer'),
          2 => ok('<html>not SIRI</html>'),
          _ => ok(siriXml),
        },
      },
    );

    expect(await h.run(duration: '4m'), 0);

    // 15 s doubled per consecutive failure: 30, 60, 120, then every 15 s.
    expect(h.seconds(Feed.bods, start), [0, 30, 90, 210, 225]);
    expect(h.manifest.single, containsPair('bodsFailed', 3));
    expect(h.manifest.single['errors'], {
      'bods HTTP 503': 1,
      'bods SocketException': 1,
      'bods FormatException': 1,
    });
    expect(h.records('fixes-2026-12-07T10.ndjson.gz'), hasLength(2));
    expect(h.warn.where((l) => l.contains('bods: HTTP 503')), hasLength(1));
  });

  test('logs one line per error type per minute', () async {
    final h = Harness(start, answers: {Feed.bods: (_, _) => status(503)});

    await h.run(duration: '3m', arguments: ['--max-backoff', '15s']);

    expect(h.http[Feed.bods], hasLength(12));
    final logged = h.warn.where((l) => l.contains('HTTP 503')).toList();
    expect(logged, hasLength(3));
    expect(logged[1], contains('(3 more since 2026-12-07T10:00:00.000Z)'));
    expect(h.manifest.single['errors'], {'bods HTTP 503': 12});
  });

  test('never logs or writes a key or the ping URL, even from errors that '
      'quote the request URL', () async {
    final h = Harness(
      DateTime.utc(2026, 12, 7, 10, 59, 30),
      routeSnapshots: true,
      answers: {
        Feed.bods: (url, call) => call == 0
            ? throw HttpException('Connection closed', uri: url)
            : ok(siriXml),
        Feed.arrivals: (url, call) => call.isEven
            ? throw HttpException('Connection closed', uri: url)
            : status(500),
        Feed.routes: (url, _) =>
            throw HttpException('Connection closed', uri: url),
        // A flow request, whose URL fits in the logged detail whole.
        Feed.tomTom: (url, call) => url.path.contains('flowSegmentData')
            ? throw HttpException('Closed', uri: url)
            : tomTomOk(url, call),
        Feed.ping: (url, call) => call == 0
            ? throw HttpException('Connection refused', uri: url)
            : CaptureResponse(503, utf8.encode('$url')),
      },
    );
    h.variables
      ..['TOMTOM_API_KEY'] = tomTomKey
      ..['CAPTURE_HEALTHCHECK_URL'] = pingUrl;

    await h.run(duration: '61m', lines: '73');

    expect(h.http[Feed.bods].first.$2.queryParameters['api_key'], bodsKey);
    expect(h.http[Feed.arrivals].first.$2.queryParameters['app_key'], tflKey);
    expect(h.http[Feed.routes].first.$2.queryParameters['app_key'], tflKey);
    expect(h.http[Feed.tomTom].first.$2.queryParameters['key'], tomTomKey);
    expect(h.http[Feed.ping], hasLength(3));
    final everything = h.everything;
    for (final secret in [bodsKey, tflKey, tomTomKey, 'ping-secret']) {
      expect(everything, isNot(contains(secret)));
    }
    expect(everything, contains('bods: HttpException'));
    expect(everything, contains('routes: HttpException'));
    expect(everything, contains('traffic-flow: HttpException'));
    expect(everything, contains('api_key=REDACTED'));
    expect(everything, contains('app_key=REDACTED'));
    expect(everything, contains('&key=REDACTED'));
  });

  test('closes the open file and writes its stats when stopped', () async {
    late final Harness h;
    h = Harness(
      DateTime.utc(2026, 12, 7, 10, 20),
      answers: {
        Feed.bods: (_, call) {
          if (call == 1) h.stop.complete();
          return ok(
            call == 0 ? siriXml : siriWith('2026-12-06T09:48:30+00:00'),
          );
        },
      },
    );

    expect(await h.run(), 0);

    expect(h.http[Feed.bods], hasLength(2));
    expect(h.http.closed, isTrue);
    expect(h.fileNames, ['fixes-2026-12-07T10.ndjson.gz', 'manifest.ndjson']);
    expect(h.records('fixes-2026-12-07T10.ndjson.gz'), hasLength(3));
    expect(h.manifest.single, containsPair('fixes', 3));
  });

  group('recovery', () {
    test(
      'finishes a file left open by a crash, and never reuses a name',
      () async {
        final h = Harness(start);
        final complete = gzip.encode(
          utf8.encode('{"vehicle":"A"}\n{"vehicle":"B"}\n'),
        );
        final cut = gzip.encode(
          utf8.encode('{"vehicle":"C"}\n{"vehicle":"D"}\n'),
        );
        File(
          '${h.out.path}/fixes-2026-12-07T09.ndjson.gz.part',
        ).writeAsBytesSync(
          [...complete, ...cut.sublist(0, cut.length - 12)],
        );
        File(
          '${h.out.path}/fixes-2026-12-07T10.ndjson.gz',
        ).writeAsBytesSync(gzip.encode(utf8.encode('{"vehicle":"E"}\n')));

        await h.run(duration: '1s');

        expect(h.fileNames, [
          'fixes-2026-12-07T09.ndjson.gz',
          'fixes-2026-12-07T10.1.ndjson.gz',
          'fixes-2026-12-07T10.ndjson.gz',
          'manifest.ndjson',
        ]);
        final recovered = h.records('fixes-2026-12-07T09.ndjson.gz');
        expect(recovered.take(2).map((r) => r['vehicle']), ['A', 'B']);
        expect(h.records('fixes-2026-12-07T10.ndjson.gz'), hasLength(1));
        expect(h.records('fixes-2026-12-07T10.1.ndjson.gz'), hasLength(2));
        expect(h.info.where((l) => l.contains('recovered')), hasLength(1));
      },
    );

    test('drops a file left open with no complete line, and a recovery cut '
        'short before its rename', () async {
      final h = Harness(start);
      final cut = gzip.encode(utf8.encode('{"vehicle":"C"}\n'));
      File(
        '${h.out.path}/fixes-2026-12-07T09.ndjson.gz.part',
      ).writeAsBytesSync(cut.sublist(0, 10));
      File(
        '${h.out.path}/fixes-2026-12-07T09.ndjson.gz.recovering',
      ).writeAsBytesSync(cut.sublist(0, 5));

      await h.run(duration: '1s');

      expect(h.fileNames, ['fixes-2026-12-07T10.ndjson.gz', 'manifest.ndjson']);
      expect(
        h.info,
        contains(
          endsWith(
            'recovered 0 lines from an unclosed '
            'fixes-2026-12-07T09.ndjson.gz.part',
          ),
        ),
      );
    });

    test('refuses to start while another capture holds the directory, and '
        'touches nothing', () async {
      final h = Harness(start);
      final part = File('${h.out.path}/fixes-2026-12-07T09.ndjson.gz.part')
        ..writeAsBytesSync(gzip.encode(utf8.encode('{"vehicle":"A"}\n')));
      final release = await holdLockElsewhere(
        File('${h.out.path}/$captureLockName'),
      );
      final int exit;
      try {
        exit = await h.run(duration: '1m');
      } finally {
        await release();
      }

      expect(exit, 1);
      expect(h.warn.single, contains('another capture is running'));
      expect(h.http[Feed.bods], isEmpty);
      expect(part.existsSync(), isTrue);
      expect(h.fileNames, ['fixes-2026-12-07T09.ndjson.gz.part']);
    });
  });

  test('stops writing for the rest of the hour after a write fails, and '
      'writes again the next', () async {
    final h = Harness(
      DateTime.utc(2026, 12, 7, 10, 59, 30),
      answers: {
        Feed.bods: (_, call) => ok(siriWith('2026-12-07T10:5$call:00+00:00')),
      },
    );
    // A directory where the hour's file would go makes opening it fail.
    Directory('${h.out.path}/fixes-2026-12-07T10.ndjson.gz.part').createSync();

    await h.run(duration: '60s');

    expect(h.manifest.map((m) => [m['paused'], m['pauseReason'], m['fixes']]), [
      [true, 'write failed', 0],
      [false, null, 2],
    ]);
    expect(
      (h.manifest.first['errors'] as Map<String, dynamic>).keys,
      [startsWith('write ')],
    );
    expect(
      h.warn.where((l) => l.endsWith('writing stopped until the next hour')),
      hasLength(1),
    );
    expect(h.records('fixes-2026-12-07T11.ndjson.gz'), hasLength(2));
  });

  group('disk guard', () {
    test('opens no file while free space is under the floor, logs it once, '
        'and resumes when the hour after has room', () async {
      final h = Harness(DateTime.utc(2026, 12, 7, 10, 30))
        ..freeBytes = (now) => now.hour < 12 ? 4 * gigabyte : 6 * gigabyte;

      await h.run(duration: '2h', lines: '73');

      expect(h.http[Feed.bods].first.$1, DateTime.utc(2026, 12, 7, 12));
      expect(h.http[Feed.arrivals].first.$1, DateTime.utc(2026, 12, 7, 12));
      expect(h.fileNames, [
        'arrivals-2026-12-07T12.ndjson.gz',
        'fixes-2026-12-07T12.ndjson.gz',
        'manifest.ndjson',
      ]);
      expect(h.manifest.map((m) => [m['hour'], m['paused'], m['freeBytes']]), [
        ['2026-12-07T10:00:00.000Z', true, 4 * gigabyte],
        ['2026-12-07T11:00:00.000Z', true, 4 * gigabyte],
        ['2026-12-07T12:00:00.000Z', false, 6 * gigabyte],
      ]);
      expect(
        h.warn.where((l) => l.contains('under the 5.0 GB floor')),
        hasLength(1),
      );
      expect(h.info.where((l) => l.contains('writing again')), hasLength(1));
    });

    test(
      'treats unknown free space as too little, and warns each hour',
      () async {
        final h = Harness(start)..freeBytes = (_) => null;

        await h.run(duration: '61m');

        expect(h.http[Feed.bods], isEmpty);
        expect(
          h.manifest.map((m) => m['pauseReason']),
          everyElement('free space unknown'),
        );
        expect(
          h.warn.where((l) => l.contains('WARNING: free space on')),
          hasLength(2),
        );
      },
    );

    test('a slow free space check never holds up a BODS poll', () async {
      final answered = Completer<int?>();
      final start = DateTime.utc(2026, 12, 7, 10, 59, 30);
      final h = Harness(
        start,
        answers: {
          Feed.bods: (_, call) {
            if (call == 3) answered.complete(6 * gigabyte);
            return ok(siriWith('2026-12-07T10:5$call:00+00:00'));
          },
        },
      )..freeBytes = (now) => now.hour < 11 ? 40 * gigabyte : answered.future;

      await h.run(duration: '75s');

      // The check at 11:00 answers only at the fourth poll, 11:00:15.
      expect(h.seconds(Feed.bods, start), [0, 15, 30, 45, 60]);
      expect(h.manifest.map((m) => [m['freeBytes'], m['fixes']]), [
        [40 * gigabyte, 3],
        [6 * gigabyte, 3],
      ]);
    });

    test('writes with unknown free space when the guard is off', () async {
      final h = Harness(start)..freeBytes = (_) => null;

      await h.run(duration: '1m', arguments: ['--min-free-gb', '0']);

      expect(h.http[Feed.bods], hasLength(4));
      expect(h.manifest.single, containsPair('paused', false));
    });
  });
}
