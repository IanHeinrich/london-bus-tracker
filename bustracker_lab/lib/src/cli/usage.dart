import 'package:args/args.dart';

/// Exit status for a usage error, as BSD's `sysexits.h` numbers it.
const exitUsage = 64;

/// Exit status for input data that cannot be used, as `sysexits.h`
/// numbers it.
const exitData = 65;

/// A command line a command cannot run. Its message is printed above the
/// usage.
class UsageException implements Exception {
  const UsageException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Parses [arguments] with [parser] and runs [run] on them.
///
/// `--help` prints [description] and the options through [info] and gives
/// 0. Arguments [parser] cannot parse, arguments left over, or a
/// [UsageException] from [run] print the problem and the usage through
/// [warn] and give [exitUsage]. [run] must throw any [UsageException]
/// before it does anything else.
Future<int> runCommand(
  ArgParser parser,
  String description,
  List<String> arguments, {
  required void Function(String) info,
  required void Function(String) warn,
  required Future<int> Function(ArgResults args) run,
}) async {
  final usage = '$description\n${parser.usage}';
  final ArgResults args;
  try {
    args = parser.parse(arguments);
  } on FormatException catch (e) {
    warn('${e.message}\n\n$usage');
    return exitUsage;
  }
  if (args['help'] as bool) {
    info(usage);
    return 0;
  }
  try {
    if (args.rest.isNotEmpty) {
      throw UsageException('Unexpected arguments: ${args.rest.join(' ')}');
    }
    return await run(args);
  } on UsageException catch (e) {
    warn('${e.message}\n\n$usage');
    return exitUsage;
  }
}

/// The `--server` option as an http or https URL.
Uri serverUrl(ArgResults args) {
  final server = Uri.tryParse(args['server'] as String);
  if (server == null ||
      !(server.isScheme('http') || server.isScheme('https')) ||
      server.host.isEmpty) {
    throw const UsageException('--server must be an http or https URL.');
  }
  return server;
}

/// The option [name] as a whole number of at least [min].
int wholeNumber(ArgResults args, String name, {required int min}) {
  final n = int.tryParse(args[name] as String);
  if (n == null || n < min) {
    throw UsageException('--$name must be a whole number of at least $min.');
  }
  return n;
}
