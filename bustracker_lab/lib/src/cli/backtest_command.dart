import 'dart:io';

import 'package:args/args.dart';
import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/fixes_reader.dart';
import 'package:bustracker_lab/src/backtest/report.dart';
import 'package:bustracker_lab/src/backtest/tracks.dart';
import 'package:bustracker_lab/src/cli/usage.dart';

const _description = '''
Usage: dart run bustracker_lab backtest (--polls <path> | --fixes <path>) --outbound <seq.json> --inbound <seq.json> [options]

Predicts each fix from the earlier ones and reports the error: straight-line
models on every bus, then core's estimators along the route line.

Options:''';

const _defaultKalman = KalmanParameters();

final _parser = ArgParser()
  ..addOption('polls', help: 'polls.jsonl capture.', valueHelp: 'path')
  ..addOption(
    'fixes',
    help:
        'A capture command fixes-*.ndjson.gz file, or a directory of them, '
        "instead of --polls. Only the buses whose last fix is on --line "
        'are read, so the along-line scores match --polls and the '
        'straight-line models score those buses alone.',
    valueHelp: 'path',
  )
  ..addOption(
    'outbound',
    help: 'TfL Route/Sequence file for the outbound direction.',
    valueHelp: 'seq.json',
  )
  ..addOption(
    'inbound',
    help: 'TfL Route/Sequence file for the inbound direction.',
    valueHelp: 'seq.json',
  )
  ..addOption(
    'line',
    help: 'Line to score along its route line. DirectionRef 1 is outbound.',
    defaultsTo: '73',
    valueHelp: 'line',
  )
  ..addFlag(
    'matcher',
    help: "Place fixes with core's MapMatcher, DirectionRef as the hint.",
    negatable: false,
  )
  ..addOption(
    'kalman-q',
    help: 'Kalman acceleration noise density, m²/s³.',
    defaultsTo: '${_defaultKalman.accelerationNoiseDensity}',
    valueHelp: 'q',
  )
  ..addOption(
    'kalman-r',
    help: 'Kalman measurement sigma, metres.',
    defaultsTo: '${_defaultKalman.measurementSigma}',
    valueHelp: 'metres',
  )
  ..addFlag(
    'tune',
    help: 'Add a grid of Kalman q and r scored along the line.',
    negatable: false,
  )
  ..addFlag(
    'no-jump-reset',
    help:
        "Turn off the Kalman filter's reset after a fix more than 50 m "
        'behind its furthest position. The baselines never reset.',
    negatable: false,
  )
  ..addFlag('help', abbr: 'h', help: 'Print this usage.', negatable: false);

/// The `backtest` command: scores the estimators over a capture and prints
/// the report to [out]. Returns the exit status.
Future<int> backtestCommand(
  List<String> arguments, {
  required StringSink out,
  required StringSink err,
}) => runCommand(
  _parser,
  _description,
  arguments,
  info: out.writeln,
  warn: err.writeln,
  run: (args) async {
    final polls = args['polls'] as String?;
    final fixes = args['fixes'] as String?;
    final outbound = args['outbound'] as String?;
    final inbound = args['inbound'] as String?;
    final q = double.tryParse(args['kalman-q'] as String);
    final r = double.tryParse(args['kalman-r'] as String);
    final line = args['line'] as String;
    final readInputs = switch ((polls, fixes)) {
      (final path?, null) =>
        (Map<RouteDirection, RouteLine> lines) =>
            BacktestInputs(readVehicleTracks(path), lines),
      (null, final path?) =>
        (Map<RouteDirection, RouteLine> lines) => BacktestInputs(
          readCaptureTracks(path, line: line),
          lines,
          buses: 'buses last on line $line',
        ),
      _ => throw const UsageException('Give one of --polls and --fixes.'),
    };
    if (outbound == null || inbound == null) {
      throw const UsageException('--outbound and --inbound are required.');
    }
    if (q == null || !q.isFinite || q < 0) {
      throw const UsageException('--kalman-q must be a number at least 0.');
    }
    if (r == null || !r.isFinite || r <= 0) {
      throw const UsageException('--kalman-r must be a number above 0.');
    }

    final BacktestInputs inputs;
    try {
      inputs = readInputs({
        RouteDirection.outbound: readRouteLine(outbound),
        RouteDirection.inbound: readRouteLine(inbound),
      });
    } on FileSystemException catch (e) {
      err.writeln('${e.message}: ${e.path}');
      return 1;
    } on InputFileException catch (e) {
      err.writeln('Cannot use $e');
      return exitData;
    }
    try {
      out.write(
        backtestReport(
          inputs,
          BacktestOptions(
            line: line,
            useMatcher: args['matcher'] as bool,
            kalman: KalmanParameters(
              accelerationNoiseDensity: q,
              measurementSigma: r,
            ),
            limits: args['no-jump-reset'] as bool
                ? const EstimatorLimits(resetJumpMetres: double.infinity)
                : const EstimatorLimits(),
            tune: args['tune'] as bool,
          ),
        ),
      );
    } on NoScorableFixesException catch (e) {
      err.writeln('$e.');
      return exitData;
    }
    return 0;
  },
);
