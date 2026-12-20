import 'dart:convert';
import 'dart:io';

/// Prints POSTGRES_PASSWORD for one service of the resolved compose config,
/// read as JSON on stdin (`docker compose config --format json`). Keeps
/// docker-compose.yaml the only place the password is written down.
Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln('usage: compose_password.dart <service>');
    exitCode = 64;
    return;
  }
  final config =
      jsonDecode(await utf8.decoder.bind(stdin).join()) as Map<String, dynamic>;
  final services = config['services'] as Map<String, dynamic>?;
  final service = services?[arguments.single] as Map<String, dynamic>?;
  final environment = service?['environment'] as Map<String, dynamic>?;
  final password = environment?['POSTGRES_PASSWORD'];
  if (password is! String || password.isEmpty) {
    stderr.writeln('No POSTGRES_PASSWORD for ${arguments.single}.');
    exitCode = 1;
    return;
  }
  stdout.write(password);
}
