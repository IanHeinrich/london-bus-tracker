import 'package:bustracker_server/src/generated/serverpod.dart';
import 'package:bustracker_server/src/server_setup.dart';

/// Builds the server and hands it to [startServer], which starts it and the
/// scheduled jobs.
void run(List<String> args) async {
  final pod = Serverpod(args);
  await startServer(pod);
}
