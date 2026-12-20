import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

const bodsKey = 'bods-secret-key-123';
const tflKey = 'tfl-secret-key-456';
const tomTomKey = 'tomtom-secret-key-789';
const pingUrl = 'https://hc-ping.com/ping-secret-uuid-0001';

final siriXml = readFixture('capture_siri_vm.xml');
final arrivalsJson = readFixture('capture_arrivals.json');

/// The first vehicle's recorded time in `capture_siri_vm.xml`.
const _lv23Recorded = '2026-12-06T09:48:15+00:00';

/// SIRI-VM with the first vehicle's recorded time replaced by [recordedAt].
String siriWith(String recordedAt) =>
    siriXml.replaceFirst(_lv23Recorded, recordedAt);

CaptureResponse ok(String body) => CaptureResponse(200, utf8.encode(body));

CaptureResponse status(int code) => CaptureResponse(code, const []);

/// TfL's route sequences answered from route 73's fixtures, whatever the
/// line.
CaptureResponse routeOk(Uri url, int _) => ok(
  readFixture(
    url.path.endsWith('/inbound')
        ? 'line73_seq_inbound.json'
        : 'line73_seq_outbound.json',
  ),
);

/// TfL's status endpoints answered from their fixtures.
CaptureResponse tflStatusOk(Uri url, int _) => ok(switch (url.path) {
  '/Road/all/Disruption' => readFixture('capture_road_disruptions.json'),
  '/Line/Mode/bus/Status' => readFixture('capture_bus_line_status.json'),
  '/Road' => readFixture('capture_road_status.json'),
  _ => throw StateError('unexpected path ${url.path}'),
});

/// TomTom answered from its fixtures.
CaptureResponse tomTomOk(Uri url, int _) => ok(
  url.path.contains('incidentDetails')
      ? readFixture('capture_tomtom_incidents.json')
      : readFixture('capture_tomtom_flow.json'),
);

/// A `/Line/Mode/bus` body naming [ids].
String busLinesJson(Iterable<String> ids) => jsonEncode([
  for (final id in ids) {'id': id, 'name': id, 'modeName': 'bus'},
]);

/// The feeds the capture calls, each answered and counted apart.
enum Feed { bods, arrivals, busLines, routes, status, tomTom, ping }

Feed _feedOf(Uri url) => switch (url.host) {
  'data.bus-data.dft.gov.uk' => Feed.bods,
  'hc-ping.com' => Feed.ping,
  'api.tomtom.com' => Feed.tomTom,
  'api.tfl.gov.uk' when url.path.endsWith('/Arrivals') => Feed.arrivals,
  'api.tfl.gov.uk' when url.path == '/Line/Mode/bus' => Feed.busLines,
  'api.tfl.gov.uk' when url.path.contains('/Route/Sequence/') => Feed.routes,
  'api.tfl.gov.uk' => Feed.status,
  _ => throw StateError('unexpected host ${url.host}'),
};

/// A feed's answer: given the request and how many requests that feed has
/// had before it (from 0), the response, or a throw.
typedef Handler = FutureOr<CaptureResponse> Function(Uri url, int call);

final _defaultHandlers = <Feed, Handler>{
  Feed.bods: (_, _) => ok(siriXml),
  Feed.arrivals: (_, _) => ok(arrivalsJson),
  Feed.busLines: (_, _) => ok(readFixture('capture_bus_lines.json')),
  Feed.routes: routeOk,
  Feed.status: (_, _) => ok('[]'),
  Feed.tomTom: (_, _) => ok('{"incidents":[]}'),
  Feed.ping: (_, _) => ok('OK'),
};

/// The HTTP boundary, answering each feed from its handler: the test's, or
/// a canned success. The status endpoints and TomTom answer empty.
class FakeHttp implements CaptureHttp {
  FakeHttp(this._clock, Map<Feed, Handler> handlers)
    : _handlers = {..._defaultHandlers, ...handlers};

  final DateTime Function() _clock;
  final Map<Feed, Handler> _handlers;
  final _requests = {for (final feed in Feed.values) feed: <(DateTime, Uri)>[]};
  var closed = false;

  /// [feed]'s requests so far, with the time each was made.
  List<(DateTime, Uri)> operator [](Feed feed) => _requests[feed]!;

  @override
  Future<CaptureResponse> get(Uri url) async {
    final feed = _feedOf(url);
    final requests = this[feed]..add((_clock(), url));
    return _handlers[feed]!(url, requests.length - 1);
  }

  @override
  void close() => closed = true;
}

/// A capture run against a fake clock that jumps forward on every wait,
/// fake HTTP and a fake free-space source, into a temporary directory
/// removed when the test ends. Route snapshots are off unless
/// [routeSnapshots]. Pass [out] to run again into an earlier run's
/// directory, as a restart would.
class Harness {
  Harness(
    this.now, {
    Map<Feed, Handler> answers = const {},
    Directory? out,
    this.routeSnapshots = false,
  }) : out = out ?? Directory.systemTemp.createTempSync('capture_test') {
    http = FakeHttp(() => now, answers);
    if (out == null) {
      addTearDown(() {
        if (this.out.existsSync()) this.out.deleteSync(recursive: true);
      });
    }
  }

  DateTime now;
  late final FakeHttp http;
  final Directory out;
  final bool routeSnapshots;
  final stop = Completer<void>();
  final info = <String>[];
  final warn = <String>[];
  FutureOr<int?> Function(DateTime now) freeBytes = (_) => 40 * gigabyte;
  final variables = <String, String>{
    'BODS_API_KEY': bodsKey,
    'TFL_APP_KEY': tflKey,
  };

  /// Runs `capture` for [duration], if given, recording arrivals for
  /// [lines] (none by default; null for every bus line), with [arguments]
  /// after, which win over these.
  Future<int> run({
    String? duration,
    String? lines = '',
    List<String> arguments = const [],
  }) => captureCommand(
    [
      '--out',
      out.path,
      if (!routeSnapshots) ...['--route-snapshot-interval', '0'],
      if (duration != null) ...['--duration', duration],
      if (lines != null) ...['--lines', lines],
      ...arguments,
    ],
    CaptureEnvironment(
      http: http,
      clock: () => now,
      sleep: (d) async => now = now.add(d),
      freeSpace: (_) async => freeBytes(now),
      stop: stop.future,
      variables: variables,
      info: info.add,
      warn: warn.add,
    ),
  );

  /// The output directory's files, the lock file left out.
  List<String> get fileNames => [
    for (final f in out.listSync())
      if (f.uri.pathSegments.lastWhere((s) => s.isNotEmpty) != captureLockName)
        f.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
  ]..sort();

  /// The lines of the closed file [name], read with the strict decoder.
  List<Map<String, dynamic>> records(String name) => [
    for (final line in const LineSplitter().convert(
      readGzipOrText(File('${out.path}/$name')),
    ))
      jsonDecode(line) as Map<String, dynamic>,
  ];

  List<Map<String, dynamic>> get manifest => [
    for (final line in File('${out.path}/manifest.ndjson').readAsLinesSync())
      jsonDecode(line) as Map<String, dynamic>,
  ];

  /// Every log line and the text of every file written.
  String get everything => [
    ...info,
    ...warn,
    for (final name in fileNames) readGzipOrText(File('${out.path}/$name')),
  ].join('\n');

  /// The times of [feed]'s requests as seconds since [start].
  List<int> seconds(Feed feed, DateTime start) => [
    for (final (at, _) in http[feed]) at.difference(start).inSeconds,
  ];
}

/// The text of [file], gunzipped with the strict decoder if its name ends
/// in `.gz`.
String readGzipOrText(File file) => file.path.endsWith('.gz')
    ? utf8.decode(gzip.decode(file.readAsBytesSync()))
    : file.readAsStringSync();

/// A SIRI-VM document holding one `polls.jsonl` line's rows, or no vehicles
/// for null.
String siriFromPoll(String? pollLine) {
  final out = StringBuffer(
    '<Siri version="2.0" xmlns="http://www.siri.org.uk/siri">'
    '<ServiceDelivery>',
  );
  if (pollLine == null) {
    out.write(
      '<ResponseTimestamp>2026-12-06T10:00:00+00:00</ResponseTimestamp>',
    );
  } else {
    final poll = jsonDecode(pollLine) as Map<String, dynamic>;
    final meta = poll['meta'] as Map<String, dynamic>;
    out.write('<ResponseTimestamp>${meta['response_ts']}</ResponseTimestamp>');
    out.write('<VehicleMonitoringDelivery>');
    for (final row in (poll['rows'] as List<dynamic>).cast<List<dynamic>>()) {
      String element(String name, Object? value) =>
          value == null ? '' : '<$name>$value</$name>';
      out.write(
        '<VehicleActivity>'
        '${element('RecordedAtTime', row[2])}'
        '<MonitoredVehicleJourney>'
        '${element('DirectionRef', row[6])}'
        '${element('PublishedLineName', row[1])}'
        '${element('DestinationRef', row[7])}'
        '<VehicleLocation>'
        '${element('Longitude', row[4])}'
        '${element('Latitude', row[3])}'
        '</VehicleLocation>'
        '${element('Bearing', row[5])}'
        '${element('VehicleRef', row[0])}'
        '</MonitoredVehicleJourney>'
        '</VehicleActivity>',
      );
    }
    out.write('</VehicleMonitoringDelivery>');
  }
  out.write('</ServiceDelivery></Siri>');
  return out.toString();
}

/// Holds [file] locked from another process, as a running capture would,
/// until the returned function is called.
Future<Future<void> Function()> holdLockElsewhere(File file) async {
  final scripts = Directory.systemTemp.createTempSync('capture_lock');
  final script = File('${scripts.path}/hold_lock.dart')
    ..writeAsStringSync('''
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final file = await File(arguments.single).open(mode: FileMode.append);
  await file.lock(FileLock.exclusive);
  stdout.writeln('locked');
  await stdin.drain<void>();
}
''');
  final holder = await Process.start(Platform.resolvedExecutable, [
    script.path,
    file.path,
  ]);
  final said = await holder.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first;
  expect(said, 'locked');
  return () async {
    holder.kill();
    await holder.exitCode;
    scripts.deleteSync(recursive: true);
  };
}
