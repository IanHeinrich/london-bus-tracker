import 'package:args/args.dart';
import 'package:bustracker_client/bustracker_client.dart' show Client;
import 'package:bustracker_lab/src/cli/usage.dart';
import 'package:bustracker_lab/src/smoke/stream_smoke.dart';
import 'package:bustracker_lab/src/util/lat_lon_box.dart';

const _description = '''
Usage: dart run bustracker_lab stream-smoke [options]

Subscribes to the live stream of a running server (directly, or through
Caddy), prints every update, changes the box once halfway to show a fresh
snapshot, and exits 0 only if a snapshot arrived and the stream stayed up for
the whole run. On failure it exits 1 and names the error type.

Options:''';

final _parser = ArgParser()
  ..addOption(
    'server',
    help: 'Server URL. Use :8880 to go through deploy/local Caddy.',
    defaultsTo: 'http://localhost:8180/',
    valueHelp: 'url',
  )
  ..addOption(
    'box',
    help: 'Viewport to subscribe to. Default is central London.',
    defaultsTo: '$smokeBox',
    valueHelp: 'minLat,minLon,maxLat,maxLon',
  )
  ..addOption(
    'seconds',
    help: 'How long to keep the stream open.',
    defaultsTo: '60',
    valueHelp: 'n',
  )
  ..addFlag('help', abbr: 'h', help: 'Print this usage.', negatable: false);

/// The `stream-smoke` command: watches the live stream of the server at
/// `--server` and reports to [out] whether it held up. Returns the exit
/// status.
Future<int> streamSmokeCommand(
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
    final LatLonBox box;
    try {
      box = LatLonBox.parse(args['box'] as String);
    } on FormatException catch (e) {
      throw UsageException('--box: ${e.message}');
    }
    final seconds = wholeNumber(args, 'seconds', min: 2);
    final server = serverUrl(args);

    final client = Client(server.toString());
    final result = await runStreamSmoke(
      open: client.live.subscribe,
      close: client.closeStreamingMethodConnections,
      box: box,
      duration: Duration(seconds: seconds),
      log: out.writeln,
    );
    out.writeln(
      '${result.passed ? 'PASS' : 'FAIL'}: ${result.snapshots} snapshots '
      '(${result.snapshotsAfterChange} after the box change), '
      '${result.deltas} deltas in '
      '${(result.elapsed.inMilliseconds / 1000).toStringAsFixed(1)}s',
    );
    final failure = result.failure;
    if (failure != null) err.writeln(failure);
    return result.passed ? 0 : 1;
  },
);
