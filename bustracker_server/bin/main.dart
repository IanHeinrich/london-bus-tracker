import 'package:bustracker_server/server.dart';
import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

/// Process entry point: configures structured logging once, then starts the
/// server.
void main(List<String> args) {
  // Structured JSON on stdout outside development, read by Docker's json-file
  // driver (rotated by Docker, shipped nowhere). The redact set strips these
  // keys from labels and payloads before any log line is written.
  ServerpodLoggerPlus.configure(
    productionWriter: const GenericJsonLogWriter(),
    minimumLevel: LogLevel.info,
    logRequests: true,
    bindTraceContext: true,
    redactKeys: const {
      'email',
      'password',
      'authorization',
      'cookie',
      'token',
      'secret',
      'apikey',
      'ip',
    },
  );

  run(args);
}
