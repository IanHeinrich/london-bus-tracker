import 'dart:convert';
import 'dart:io';

import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import 'support/capture_harness.dart';
import 'support/fixtures.dart';

/// A capture fix line of [vehicle] on [line] recorded [second] seconds
/// after 10:00.
String _fix(String vehicle, String line, int second) => jsonEncode({
  'poll': '2026-12-07T10:00:00.000Z',
  'vehicle': vehicle,
  'line': line,
  'direction': '1',
  'lat': 51.5 + second / 100000,
  'lon': -0.1,
  'recordedAt': DateTime.utc(
    2026,
    12,
    7,
    10,
  ).add(Duration(seconds: second)).toIso8601String(),
});

List<int> _gzipLines(Iterable<String> lines) =>
    gzip.encode(utf8.encode(lines.map((l) => '$l\n').join()));

String _describe(Map<String, List<CapturedFix>> tracks) => [
  for (final MapEntry(key: ref, value: fixes) in tracks.entries)
    for (final f in fixes)
      '$ref ${f.recordedAt.toIso8601String()} ${f.line} '
          '${f.directionRef} ${f.position.lat} ${f.position.lon}',
].join('\n');

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('fixes_reader'));
  tearDown(() => dir.deleteSync(recursive: true));

  test(
    'the backtest reads captured fixes exactly as it reads polls.jsonl',
    () async {
      final pollLines = File(fixture('polls_route73.jsonl')).readAsLinesSync();
      final h = Harness(
        DateTime.utc(2026, 12, 6, 9, 48),
        answers: {
          Feed.bods: (_, call) => ok(
            siriFromPoll(call < pollLines.length ? pollLines[call] : null),
          ),
        },
      );

      await h.run(duration: '${pollLines.length * 15}s');

      expect(h.http[Feed.bods], hasLength(pollLines.length));
      final lines = {
        RouteDirection.outbound: readRouteLine(
          fixture('line73_seq_outbound.json'),
        ),
        RouteDirection.inbound: readRouteLine(
          fixture('line73_seq_inbound.json'),
        ),
      };
      final fromPolls = readVehicleTracks(fixture('polls_route73.jsonl'));
      final fromCapture = readCaptureTracks(h.out.path);

      expect(fromCapture, isNotEmpty);
      expect(fromCapture.keys.toSet(), fromPolls.keys.toSet());
      expect(_describe(fromCapture), _describe(fromPolls));
      expect(
        backtestReport(
          BacktestInputs(fromCapture, lines),
          const BacktestOptions(),
        ),
        backtestReport(
          BacktestInputs(fromPolls, lines),
          const BacktestOptions(),
        ),
      );
    },
  );

  test('reads only the buses last on the line asked for, from every hourly '
      'fixes file in a directory, the open hour included', () {
    File('${dir.path}/fixes-2026-12-07T10.ndjson.gz').writeAsBytesSync(
      _gzipLines([
        _fix('A', '73', 0),
        _fix('B', '25', 0),
        _fix('A', '73', 20),
        _fix('B', '25', 20),
        _fix('B', '25', 40),
        _fix('B', '25', 60),
      ]),
    );
    File(
      '${dir.path}/fixes-2026-12-07T11.ndjson.gz.part',
    ).writeAsBytesSync(
      _gzipLines([_fix('A', '73', 3640), _fix('A', '73', 3620)]),
    );
    File(
      '${dir.path}/arrivals-2026-12-07T10.ndjson.gz',
    ).writeAsBytesSync(_gzipLines(['{"vehicle":"A"}']));

    final tracks = readCaptureTracks(dir.path, line: '73');

    expect(tracks.keys, ['A']);
    expect(
      tracks['A']!.map(
        (f) => f.recordedAt.difference(DateTime.utc(2026, 12, 7, 10)).inSeconds,
      ),
      [0, 20, 3620, 3640],
    );
  });

  test('keeps every fix of a bus whose last fix is on the line, and none of '
      'one that left it, exactly as from polls.jsonl', () {
    // V runs 25 then 73; W runs 73 then 25.
    final fixes = [
      ('V', '25', 0),
      ('W', '73', 0),
      ('V', '25', 20),
      ('W', '73', 20),
      ('V', '73', 40),
      ('W', '73', 40),
      ('V', '73', 60),
      ('W', '25', 60),
      ('V', '73', 80),
    ];
    File('${dir.path}/fixes-2026-12-07T10.ndjson.gz').writeAsBytesSync(
      _gzipLines([for (final (v, line, s) in fixes) _fix(v, line, s)]),
    );
    final polls = File('${dir.path}/polls.jsonl')
      ..writeAsStringSync(
        jsonEncode({
          'meta': <String, Object>{},
          'rows': [
            for (final (v, line, s) in fixes)
              [
                v,
                line,
                jsonDecode(_fix(v, line, s))['recordedAt'],
                '${51.5 + s / 100000}',
                '-0.1',
                null,
                '1',
                null,
              ],
          ],
        }),
      );

    final fromCapture = readCaptureTracks(dir.path, line: '73');
    final fromPolls = readVehicleTracks(polls.path);

    expect(fromCapture.keys, ['V']);
    expect(fromPolls.keys, unorderedEquals(['V', 'W']));
    expect(_describe(fromCapture), _describe({'V': fromPolls['V']!}));
    expect(fromCapture['V']!.map((f) => f.line), [
      '25',
      '25',
      '73',
      '73',
      '73',
    ]);
  });

  test('reads the complete fixes of a file cut short by a crash', () {
    final part = File('${dir.path}/fixes-2026-12-07T10.ndjson.gz.part');
    final cut = _gzipLines([_fix('A', '73', 80)]);
    part.writeAsBytesSync([
      ..._gzipLines([for (var s = 0; s < 80; s += 20) _fix('A', '73', s)]),
      ...cut.sublist(0, cut.length - 12),
    ]);

    final tracks = readCaptureTracks(part.path);

    expect(tracks['A'], hasLength(4));
  });
}
