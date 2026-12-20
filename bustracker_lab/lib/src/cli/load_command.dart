import 'package:args/args.dart';
import 'package:bustracker_lab/src/cli/usage.dart';
import 'package:bustracker_lab/src/load/load_report.dart';
import 'package:bustracker_lab/src/load/load_plan.dart';
import 'package:bustracker_lab/src/load/load_runner.dart';
import 'package:bustracker_lab/src/load/load_transport.dart';
import 'package:bustracker_lab/src/load/process_sampler.dart';

const _description = '''
Usage: dart run bustracker_lab load [options]

Simulates app clients against a running server, each from its own address
(X-Client-IP 10.x.y.z): a live stream over a z15 map in central London, its
nearest stop's arrivals and its ten Nearby stops every 30 s, and a search
now and then. Steps up through --steps, holding each, and prints a table per
step. Meant for a development server started with
BUSTRACKER_LOAD_TEST_LIMIT_FACTOR set; never against a server you do not run.

Options:''';

final _parser = ArgParser()
  ..addOption(
    'server',
    help: 'Server URL.',
    defaultsTo: 'http://localhost:8180/',
    valueHelp: 'url',
  )
  ..addOption(
    'steps',
    help: 'Clients at each step, rising.',
    defaultsTo: '50,200,500',
    valueHelp: 'n,n,...',
  )
  ..addOption(
    'hold',
    help: 'Seconds each step runs once its clients have joined.',
    defaultsTo: '120',
    valueHelp: 'seconds',
  )
  ..addOption(
    'ramp',
    help: "Seconds over which a step's new clients join.",
    defaultsTo: '15',
    valueHelp: 'seconds',
  )
  ..addOption(
    'pid',
    help: "The server's process id, to report its memory and CPU per step.",
    valueHelp: 'pid',
  )
  ..addFlag('help', abbr: 'h', help: 'Print this usage.', negatable: false);

/// The `load` command: runs the load test against `--server` and prints a
/// table per step to [out]. Returns the exit status.
Future<int> loadCommand(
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
    final server = serverUrl(args);
    final steps = _steps(args['steps'] as String);
    final hold = wholeNumber(args, 'hold', min: 1);
    final ramp = wholeNumber(args, 'ramp', min: 0);
    final pidText = args['pid'] as String?;
    final pid = pidText == null ? null : int.tryParse(pidText);
    if (pidText != null && pid == null) {
      throw const UsageException('--pid must be a process id.');
    }

    final transport = IoLoadTransport(server);
    try {
      final results = await runLoad(
        transport: transport,
        plan: LoadPlan(
          steps: steps,
          hold: Duration(seconds: hold),
          ramp: Duration(seconds: ramp),
        ),
        sampler: pid == null ? null : ProcessSampler(pid),
        log: out.writeln,
        onStep: (result) => out.writeln(loadReport([result])),
      );
      out
        ..writeln('All steps:')
        ..writeln(loadReport(results));
    } finally {
      await transport.close();
    }
    return 0;
  },
);

/// [text] as client counts: whole numbers above 0, none below the one
/// before.
List<int> _steps(String text) {
  final steps = <int>[];
  for (final part in text.split(',')) {
    final n = int.tryParse(part.trim());
    if (n == null || n < 1 || (steps.isNotEmpty && n < steps.last)) {
      throw const UsageException(
        '--steps must be whole numbers above 0, rising.',
      );
    }
    steps.add(n);
  }
  return steps;
}
