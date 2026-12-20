import 'package:serverpod/serverpod.dart';

import 'brevo_email_sender.dart';
import 'debug_email_sender.dart';
import 'email_sender.dart';

/// Brevo when a key and a sender address are configured. Without them, the
/// console in development only, and in every other run mode a sender that
/// refuses: alerts failing loudly beats alerts quietly going to a server's
/// log.
EmailSender selectEmailSender(Serverpod pod) {
  final apiKey = pod.getPassword('brevoApiKey');
  final senderEmail = pod.getPassword('brevoSenderEmail');
  if (apiKey != null &&
      apiKey.isNotEmpty &&
      senderEmail != null &&
      senderEmail.isNotEmpty) {
    return BrevoEmailSender(apiKey: apiKey, senderEmail: senderEmail);
  }
  if (pod.runMode == ServerpodRunMode.development) {
    return const DebugEmailSender();
  }
  return const _MisconfiguredEmailSender();
}

class _MisconfiguredEmailSender implements EmailSender {
  const _MisconfiguredEmailSender();

  Never _refuse() => throw const EmailSendException(
    'brevoApiKey or brevoSenderEmail is not configured; refusing to send or '
    'log email.',
  );

  @override
  Future<void> sendAlert(
    Session session, {
    required String email,
    required String subject,
    required String text,
  }) async => _refuse();
}
