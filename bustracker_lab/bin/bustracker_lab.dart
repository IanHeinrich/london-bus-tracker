import 'dart:async';
import 'dart:io';

import 'package:bustracker_lab/bustracker_lab.dart';

const _usage = '''
bustracker_lab: capture and backtest tools. Never shipped.

Usage: dart run bustracker_lab <command> [arguments]

Commands:
  capture       record BODS fixes, TfL arrivals and traffic into hourly files
  backtest      score estimators against the next real GPS fix
  stream-smoke  subscribe to the live stream of a running server
  load          simulate many app clients against a development server

Options:
  -h, --help  Print this usage.''';

final _commands = <String, Future<int> Function(List<String> arguments)>{
  'capture': _capture,
  'backtest': (arguments) =>
      backtestCommand(arguments, out: stdout, err: stderr),
  'stream-smoke': (arguments) =>
      streamSmokeCommand(arguments, out: stdout, err: stderr),
  'load': (arguments) => loadCommand(arguments, out: stdout, err: stderr),
};

Future<void> main(List<String> arguments) async {
  final status = await _run(arguments);
  await stdout.flush();
  await stderr.flush();
  // An open WebSocket or a pending poll timer must not keep the process
  // alive.
  exit(status);
}

Future<int> _run(List<String> arguments) async {
  final name = arguments.firstOrNull;
  final command = _commands[name];
  if (command != null) return command(arguments.skip(1).toList());
  if (name == null || name == '-h' || name == '--help') {
    stdout.writeln(_usage);
    return 0;
  }
  stderr.writeln('Unknown command "$name".\n\n$_usage');
  return exitUsage;
}

Future<int> _capture(List<String> arguments) async {
  final stop = Completer<void>();
  void onSignal(ProcessSignal signal) {
    // A second signal means the clean stop is taking too long.
    if (stop.isCompleted) exit(130);
    stderr.writeln('$signal: closing the current files');
    stop.complete();
  }

  final signals = [
    ProcessSignal.sigint.watch().listen(onSignal),
    // Windows cannot watch SIGTERM.
    if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(onSignal),
  ];
  try {
    return await captureCommand(
      arguments,
      CaptureEnvironment.system(stop: stop.future),
    );
  } finally {
    for (final signal in signals) {
      await signal.cancel();
    }
  }
}
