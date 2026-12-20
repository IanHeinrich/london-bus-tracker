import 'dart:io' show stderr;

import 'package:serverpod/serverpod.dart';
import 'package:serverpod_logger_plus/serverpod_logger_plus.dart';

/// Logs an unexpected [error] in a background loop as [message], with its
/// stack trace, through [session] when there is one. Otherwise, or if that
/// fails (the session may already be closed), writes only [message] and the
/// error's type to stderr: the error's text could quote a request. Never
/// throws, so the loop goes on.
Future<void> logCrash(
  Session? session,
  String message,
  Object error,
  StackTrace stackTrace,
) async {
  if (session != null) {
    try {
      await session.logger.error(
        message,
        exception: error,
        stackTrace: stackTrace,
      );
      return;
    } catch (_) {
      // Fall through to stderr.
    }
  }
  stderr.writeln('$message: ${error.runtimeType}');
}
