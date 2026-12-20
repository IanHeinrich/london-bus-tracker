import 'dart:io';

import 'package:bustracker_lab/src/capture/capture_http.dart';
import 'package:bustracker_lab/src/capture/disk_space.dart';
import 'package:bustracker_lab/src/capture/traffic_records.dart';

/// What to capture, where, and for how long.
class CaptureOptions {
  const CaptureOptions({
    required this.outDirectory,
    required this.bodsApiKey,
    this.tflAppKey,
    this.tomTomApiKey,
    this.healthcheckUrl,
    this.operatorRef = 'TFLO',
    this.bodsInterval = const Duration(seconds: 15),
    this.tflInterval = const Duration(seconds: 60),
    this.lines,
    this.tflBatchSize = 20,
    this.busLinesInterval = const Duration(days: 1),
    this.routeSnapshotInterval = const Duration(days: 7),
    this.routeRequestGap = defaultRouteRequestGap,
    this.routeAttempts = 3,
    this.until,
    this.minFreeBytes = 5 * gigabyte,
    this.maxBackoff = const Duration(minutes: 5),
    this.tflStatusInterval = const Duration(minutes: 5),
    this.tomTomIncidentsInterval = const Duration(minutes: 30),
    this.tomTomFlowInterval = const Duration(minutes: 75),
    this.trafficPoints = trafficSamplePoints,
  });

  /// Where the hourly files and [manifestName] go.
  final String outDirectory;

  /// Never logged.
  final String bodsApiKey;

  /// The TfL app key, or null to call TfL keyless. Never logged.
  final String? tflAppKey;

  /// The TomTom key, or null to record no TomTom traffic. Never logged or
  /// stored.
  final String? tomTomApiKey;

  /// A healthchecks.io-style ping URL, or null to ping nothing. GET with
  /// a `start` path segment added at start, then as each hour closes: as it
  /// is if the hour recorded BODS fixes, with a `fail` segment if not. A
  /// query is kept. Never logged.
  final String? healthcheckUrl;

  /// The BODS operator whose vehicles are polled.
  final String operatorRef;

  final Duration bodsInterval;

  /// The time between rounds of TfL arrivals requests. A round's requests
  /// are spread evenly across it, not sent together.
  final Duration tflInterval;

  /// TfL line ids to record arrivals for, or null for every bus line, from
  /// `/Line/Mode/bus`. Empty records none.
  final List<String>? lines;

  /// Lines per `/Line/{ids}/Arrivals` request.
  final int tflBatchSize;

  /// The time between fetches of the bus line list, `/Line/Mode/bus`.
  final Duration busLinesInterval;

  /// The time between snapshots of every bus line's route sequences, both
  /// directions, or null for none.
  final Duration? routeSnapshotInterval;

  /// The time between route sequence requests within a snapshot.
  final Duration routeRequestGap;

  /// How many times a snapshot asks for one route sequence before it gives
  /// up on it.
  final int routeAttempts;

  /// When to stop, or null to run until a stop signal.
  final DateTime? until;

  /// The free space below which no new hourly file is opened.
  final int minFreeBytes;

  /// The longest wait between retries after errors.
  final Duration maxBackoff;

  /// The time between TfL road disruption, bus line status and road
  /// corridor polls.
  final Duration tflStatusInterval;

  /// The time between TomTom Incident Details requests for London.
  final Duration tomTomIncidentsInterval;

  /// The time between rounds of TomTom Flow Segment Data requests, one per
  /// point in [trafficPoints].
  final Duration tomTomFlowInterval;

  /// Where TomTom's flow is asked for.
  final List<TrafficPoint> trafficPoints;
}

/// Bytes in a gigabyte, 10^9.
const gigabyte = 1000 * 1000 * 1000;

const defaultRouteRequestGap = Duration(seconds: 3);

/// How far off the next BODS poll must be for a route request to start, at
/// most: a slow route answer then cannot hold the poll up.
const bodsClearance = Duration(seconds: 10);

/// The boundaries the capture runs against: HTTP, the clock, waiting,
/// free disk space, the stop signal and the log.
class CaptureEnvironment {
  CaptureEnvironment({
    required this.http,
    required this.clock,
    required this.sleep,
    required this.freeSpace,
    required this.stop,
    required this.variables,
    required this.info,
    required this.warn,
  });

  /// The real machine: `dart:io` HTTP, the system clock in UTC, timers,
  /// `df`, the process environment, stdout and stderr.
  factory CaptureEnvironment.system({required Future<void> stop}) =>
      CaptureEnvironment(
        http: IoCaptureHttp(),
        clock: () => DateTime.now().toUtc(),
        sleep: Future<void>.delayed,
        freeSpace: systemFreeSpace,
        stop: stop,
        variables: Platform.environment,
        info: stdout.writeln,
        warn: stderr.writeln,
      );

  final CaptureHttp http;
  final DateTime Function() clock;
  final Future<void> Function(Duration) sleep;

  /// Free space on the output directory's filesystem.
  final FreeSpace freeSpace;

  /// Completes when the capture should close its files and stop.
  final Future<void> stop;

  /// Environment variables, for the keys.
  final Map<String, String> variables;

  /// Progress lines.
  final void Function(String) info;

  /// Error lines.
  final void Function(String) warn;
}

final bodsFeedUri = Uri.parse(
  'https://data.bus-data.dft.gov.uk/api/v1/datafeed/',
);

final tflApiUri = Uri.parse('https://api.tfl.gov.uk/');

final tomTomApiUri = Uri.parse('https://api.tomtom.com/');

/// Greater London's bounding box for TomTom's Incident Details, as
/// `minLon,minLat,maxLon,maxLat`: about 59 by 45 km, 2,600 km², inside the
/// 10,000 km² a request may cover.
const londonBoundingBox = '-0.5103,51.2868,0.3340,51.6919';

/// The zoom TomTom's Flow Segment Data is asked at: street level, so the
/// smaller roads buses use are in its flow data, not only trunk roads.
const tomTomFlowZoom = 16;

// The kind of file each source writes, which also names the source in the
// manifest and the log.
const fixesKind = 'fixes';
const arrivalsKind = 'arrivals';
const roadDisruptionsKind = 'road-disruptions';
const busLineStatusKind = 'bus-line-status';
const roadStatusKind = 'road-status';
const trafficIncidentsKind = 'traffic-incidents';
const trafficFlowKind = 'traffic-flow';

/// TfL route sequence records, one per line and direction a snapshot.
const routesKind = 'routes';

/// The TfL bus line list, which writes no file: it names the lines whose
/// arrivals and routes are recorded.
const busLinesKind = 'bus-lines';

/// The file in the output directory holding the start time of the last
/// route snapshot to finish, from which the next is due.
const routeSnapshotStateName = 'routes-snapshot.json';

/// One stats line per closed hour.
const manifestName = 'manifest.ndjson';
