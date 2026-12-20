import 'package:bustracker_server/src/features/health/email/email_sender.dart';
import 'package:serverpod/serverpod.dart';

/// One alert as the server would have emailed it.
typedef RecordedAlert = ({String email, String subject, String text});

/// Records every alert in order instead of sending it.
class RecordingEmailSender implements EmailSender {
  final alerts = <RecordedAlert>[];

  @override
  Future<void> sendAlert(
    Session session, {
    required String email,
    required String subject,
    required String text,
  }) async {
    alerts.add((email: email, subject: subject, text: text));
  }
}
