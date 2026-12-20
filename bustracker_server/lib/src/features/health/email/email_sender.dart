import 'package:serverpod/serverpod.dart';

/// Sends the health watcher's alerts to the operator.
abstract interface class EmailSender {
  /// Emails a plain-text operational alert to [email], the operator's
  /// address. [text] must hold nothing personal, client addresses included.
  Future<void> sendAlert(
    Session session, {
    required String email,
    required String subject,
    required String text,
  });
}

/// A send that did not go through.
///
/// Carries transport-level facts only: never the recipient or a response
/// body. Exceptions end up in logs.
class EmailSendException implements Exception {
  const EmailSendException(this.message);

  final String message;

  @override
  String toString() => 'EmailSendException: $message';
}
