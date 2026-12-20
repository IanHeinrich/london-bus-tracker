import 'package:serverpod/serverpod.dart' show LogLevel;
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';
import 'package:test/test.dart';

/// One call that reached the writer.
class LoggedRecord {
  LoggedRecord(this.message, this.severity, this.payload, this.exception);

  final String message;
  final LogLevel severity;
  final Map<String, dynamic>? payload;
  final Object? exception;

  @override
  String toString() => '$severity $message $payload $exception';
}

/// The structured-log sink, kept in memory so a test can read what the
/// server logged.
class RecordingLogWriter implements LogWriter {
  final List<LoggedRecord> records = [];

  @override
  Future<void> write(
    String message, {
    required LogLevel severity,
    required DateTime timestamp,
    Map<String, dynamic>? payload,
    Map<String, String>? labels,
    Object? exception,
    StackTrace? stackTrace,
    String? traceId,
    String? spanId,
  }) async {
    records.add(LoggedRecord(message, severity, payload, exception));
  }
}

/// Sends what the server logs, from info up, to the writer returned, for the
/// whole suite. Call it first in `main`.
RecordingLogWriter recordLogs() {
  final logs = RecordingLogWriter();
  setUpAll(
    () => ServerpodLoggerPlus.configure(
      productionWriter: logs,
      minimumLevel: LogLevel.info,
    ),
  );
  return logs;
}
