import 'package:serverpod/serverpod.dart';

import 'email_sender.dart';

/// The development [EmailSender]: logs each alert instead of sending it.
///
/// It is selected only in development; `selectEmailSender` chooses Brevo
/// whenever a key is configured and refuses to send in any other run mode
/// without one.
class DebugEmailSender implements EmailSender {
  const DebugEmailSender();

  @override
  Future<void> sendAlert(
    Session session, {
    required String email,
    required String subject,
    required String text,
  }) async {
    session.log(
      'DebugEmailSender: alert for $email: $subject\n$text',
      level: LogLevel.info,
    );
  }
}
