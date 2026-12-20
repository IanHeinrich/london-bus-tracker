import 'dart:io';

import 'package:args/args.dart';
import 'package:bustracker_lab/src/capture/capture_lock.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/capture_run.dart';
import 'package:bustracker_lab/src/capture/schedule.dart';
import 'package:bustracker_lab/src/cli/usage.dart';

final _description =
    '''
Usage: bustracker_lab capture --out <dir> [options]

Records every BODS SIRI-VM fix for one operator (all London by default),
TfL arrival predictions for every bus line (or the lines given), TfL road
disruptions, bus line status and road corridor status, a weekly snapshot of
every bus line's route sequences both ways, and with a TomTom key TomTom
incidents and flow, into hourly gzipped NDJSON files rotated on the UTC
hour, with one stats line per hour in $manifestName. Stops cleanly on
SIGINT or SIGTERM, or at --duration or --until. One capture at a time may
write to a directory.

The bus line list comes from /Line/Mode/bus at start and once a day after.
A round of arrivals requests is spread evenly across --tfl-interval, and
route sequences go one request every
${compactDuration(defaultRouteRequestGap)} between the other polls, only while the next BODS poll is
more than ${compactDuration(bodsClearance)} off, or two thirds of --bods-interval if that is shorter.
A finished route snapshot records its start in $routeSnapshotStateName in
--out; the next is due
--route-snapshot-interval after that, so a restart does not fetch them
again, and a snapshot cut short by a restart runs again in full.

Environment:
  BODS_API_KEY             required
  TFL_APP_KEY              optional; TfL works keyless at a lower rate limit
  TOMTOM_API_KEY           optional; without it no TomTom traffic is
                           recorded
  CAPTURE_HEALTHCHECK_URL  optional; a healthchecks.io-style ping URL, never
                           logged. GET with /start added to its path at
                           start, then as each hour closes: as it is if the
                           hour recorded BODS fixes, with /fail if not. Any
                           query is kept

Options:''';

/// The longest time an option takes: past any real run, and short enough
/// that adding it to the clock cannot overflow a [DateTime].
const maxCaptureDuration = Duration(days: 3650);

/// The largest `--min-free-gb`: a petabyte, past any disk the capture
/// runs on, and small enough that the floor in bytes fits an int.
const _maxMinFreeGb = 1000000;

final _parser = ArgParser()
  ..addOption('out', help: 'Output directory.', valueHelp: 'dir')
  ..addOption(
    'bods-interval',
    help: 'Time between BODS polls.',
    defaultsTo: '15s',
    valueHelp: 'time',
  )
  ..addOption(
    'tfl-interval',
    help:
        'Time between rounds of TfL arrivals requests, each round spread '
        'evenly across it.',
    defaultsTo: '60s',
    valueHelp: 'time',
  )
  ..addOption(
    'tfl-status-interval',
    help:
        'Time between TfL road disruption, bus line status and road '
        'corridor polls, on clock-aligned slots.',
    defaultsTo: '5m',
    valueHelp: 'time',
  )
  ..addOption(
    'tomtom-incidents-interval',
    help:
        'Time between TomTom Incident Details requests for London, on '
        'clock-aligned slots. Mind the monthly free quota.',
    defaultsTo: '30m',
    valueHelp: 'time',
  )
  ..addOption(
    'tomtom-flow-interval',
    help:
        'Time between rounds of TomTom Flow Segment Data requests, one per '
        'sample point, on clock-aligned slots. Mind the monthly free quota.',
    defaultsTo: '75m',
    valueHelp: 'time',
  )
  ..addOption(
    'lines',
    help:
        'TfL line ids to record arrivals for; all for every bus line, '
        'listed daily from /Line/Mode/bus; empty for none.',
    defaultsTo: 'all',
    valueHelp: 'id,id,...',
  )
  ..addOption(
    'tfl-batch',
    help: 'Lines per /Line/{ids}/Arrivals request.',
    defaultsTo: '20',
    valueHelp: 'n',
  )
  ..addOption(
    'route-snapshot-interval',
    help:
        'Time between snapshots of every bus line route sequence, both '
        'directions, one request every '
        '${compactDuration(defaultRouteRequestGap)}; at least 1d, or 0 for '
        'none.',
    defaultsTo: '7d',
    valueHelp: 'time',
  )
  ..addOption(
    'operator',
    help: 'BODS operatorRef to poll.',
    defaultsTo: 'TFLO',
    valueHelp: 'ref',
  )
  ..addOption(
    'duration',
    help: 'Stop after this long, such as 90m, 12h or 7d.',
    valueHelp: 'time',
  )
  ..addOption(
    'until',
    help: 'Stop at this time, with its zone, such as 2026-12-14T10:00Z.',
    valueHelp: 'iso-time',
  )
  ..addOption(
    'min-free-gb',
    help:
        'Open no new hourly file while the output filesystem has less free '
        'than this; 0 turns the guard off.',
    defaultsTo: '5',
    valueHelp: 'gb',
  )
  ..addOption(
    'max-backoff',
    help: 'Longest wait between retries after errors.',
    defaultsTo: '5m',
    valueHelp: 'time',
  )
  ..addFlag('help', abbr: 'h', help: 'Print this usage.', negatable: false);

/// The `capture` command: parses [arguments], reads the keys from
/// [environment]'s variables, and runs the capture until it stops. Returns
/// the exit status.
Future<int> captureCommand(
  List<String> arguments,
  CaptureEnvironment environment,
) => runCommand(
  _parser,
  _description,
  arguments,
  info: environment.info,
  warn: environment.warn,
  run: (args) async {
    final options = _options(args, environment);
    final out = options.outDirectory;
    try {
      await Directory(out).create(recursive: true);
    } on FileSystemException catch (e) {
      environment.warn('Cannot create $out: ${e.message}');
      return 1;
    }
    try {
      await runCapture(options, environment);
    } on CaptureLockException catch (e) {
      environment.warn('Cannot capture: $e.');
      return 1;
    }
    return 0;
  },
);

/// The options [args] and [environment]'s variables ask for. Throws a
/// [UsageException] for the first that is wrong.
CaptureOptions _options(ArgResults args, CaptureEnvironment environment) {
  final out = args['out'] as String?;
  if (out == null || out.isEmpty) {
    throw const UsageException('--out is required.');
  }
  final bodsInterval = _interval(args, 'bods-interval', example: '15s');
  final tflInterval = _interval(args, 'tfl-interval', example: '30s');
  final maxBackoff = _interval(args, 'max-backoff', example: '5m');
  final tflStatusInterval = _interval(
    args,
    'tfl-status-interval',
    example: '5m',
  );
  final incidentsInterval = _interval(
    args,
    'tomtom-incidents-interval',
    example: '30m',
  );
  final flowInterval = _interval(args, 'tomtom-flow-interval', example: '75m');
  final batch = wholeNumber(args, 'tfl-batch', min: 1);
  final routeSnapshotInterval = parseCaptureDuration(
    args['route-snapshot-interval'] as String,
  );
  if (routeSnapshotInterval == null ||
      routeSnapshotInterval > Duration.zero &&
          routeSnapshotInterval < const Duration(days: 1)) {
    throw const UsageException(
      '--route-snapshot-interval must be a time of at least 1d, such as '
      '7d, or 0 for none.',
    );
  }
  final minFreeGb = double.tryParse(args['min-free-gb'] as String);
  if (minFreeGb == null ||
      !minFreeGb.isFinite ||
      minFreeGb < 0 ||
      minFreeGb > _maxMinFreeGb) {
    throw const UsageException(
      '--min-free-gb must be a number from 0 to $_maxMinFreeGb.',
    );
  }
  final stopAt = _stopAt(args, environment.clock());

  final linesText = (args['lines'] as String).trim().toLowerCase();
  final variables = environment.variables;
  String? variable(String name) {
    final value = variables[name]?.trim() ?? '';
    return value.isEmpty ? null : value;
  }

  final bodsKey = variable('BODS_API_KEY');
  if (bodsKey == null) {
    throw const UsageException('BODS_API_KEY is not set.');
  }
  final healthcheck = variable('CAPTURE_HEALTHCHECK_URL');
  if (healthcheck != null) {
    final uri = Uri.tryParse(healthcheck);
    if (uri == null ||
        !(uri.isScheme('https') || uri.isScheme('http')) ||
        uri.host.isEmpty) {
      throw const UsageException(
        'CAPTURE_HEALTHCHECK_URL must be an http or https URL.',
      );
    }
  }

  return CaptureOptions(
    outDirectory: out,
    bodsApiKey: bodsKey,
    tflAppKey: variable('TFL_APP_KEY'),
    tomTomApiKey: variable('TOMTOM_API_KEY'),
    healthcheckUrl: healthcheck,
    operatorRef: args['operator'] as String,
    bodsInterval: bodsInterval,
    tflInterval: tflInterval,
    lines: linesText == 'all'
        ? null
        : [
            for (final id in linesText.split(','))
              if (id.trim().isNotEmpty) id.trim(),
          ],
    tflBatchSize: batch,
    routeSnapshotInterval: routeSnapshotInterval == Duration.zero
        ? null
        : routeSnapshotInterval,
    until: stopAt,
    minFreeBytes: (minFreeGb * gigabyte).round(),
    maxBackoff: maxBackoff,
    tflStatusInterval: tflStatusInterval,
    tomTomIncidentsInterval: incidentsInterval,
    tomTomFlowInterval: flowInterval,
  );
}

/// The option [name] as a time of at least 1s.
Duration _interval(ArgResults args, String name, {required String example}) {
  final interval = parseCaptureDuration(args[name] as String);
  if (interval == null || interval < const Duration(seconds: 1)) {
    throw UsageException(
      '--$name must be a time from 1s to '
      '${compactDuration(maxCaptureDuration)}, such as $example.',
    );
  }
  return interval;
}

/// A time part ending in a zone designator: `Z`, or an offset such as
/// `+01:00`, `+0100` or `+01`. The `T` keeps a bare date's `-14` from
/// passing as an offset.
final _zone = RegExp(r'[tT ].*(?:[zZ]|[+-]\d\d(?::?\d\d)?)$');

/// The earlier of `--until` and now plus `--duration`, or null for
/// neither.
DateTime? _stopAt(ArgResults args, DateTime now) {
  final durationText = args['duration'] as String?;
  final untilText = args['until'] as String?;
  DateTime? stopAt;
  if (untilText != null) {
    // Without a zone the time would be read in the machine's own, which on
    // a server is rarely the one meant.
    final until = _zone.hasMatch(untilText.trim())
        ? DateTime.tryParse(untilText.trim())
        : null;
    if (until == null) {
      throw const UsageException(
        '--until must be an ISO-8601 time with its zone, such as '
        '2026-12-14T10:00Z.',
      );
    }
    stopAt = until.toUtc();
  }
  if (durationText != null) {
    final duration = parseCaptureDuration(durationText);
    if (duration == null) {
      throw UsageException(
        '--duration must be a time up to '
        '${compactDuration(maxCaptureDuration)}, such as 90m, 12h or 7d.',
      );
    }
    final end = now.add(duration);
    if (stopAt == null || end.isBefore(stopAt)) stopAt = end;
  }
  return stopAt;
}

final _durationPattern = RegExp(r'^(\d+)(s|m|h|d)?$');

/// [text] such as `15s`, `90m`, `12h` or `7d` as a duration; a bare number
/// is seconds. Null if it is not one of those, or is over
/// [maxCaptureDuration].
Duration? parseCaptureDuration(String text) {
  final match = _durationPattern.firstMatch(text.trim());
  if (match == null) return null;
  final unit = switch (match[2]) {
    'm' => const Duration(minutes: 1),
    'h' => const Duration(hours: 1),
    'd' => const Duration(days: 1),
    _ => const Duration(seconds: 1),
  };
  final n = int.tryParse(match[1]!);
  if (n == null || n > maxCaptureDuration.inSeconds ~/ unit.inSeconds) {
    return null;
  }
  return unit * n;
}
