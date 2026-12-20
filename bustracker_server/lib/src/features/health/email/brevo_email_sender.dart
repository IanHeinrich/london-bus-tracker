import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:serverpod/serverpod.dart';

import 'email_sender.dart';

/// [EmailSender] on Brevo's transactional REST API.
///
/// A plain HTTPS POST, no SDK: one endpoint, one auth header.
///
/// Failures throw [EmailSendException] with the HTTP status or exception type
/// and nothing else: no recipient, no response body. Brevo's error
/// bodies echo the request back, which must never reach a log.
class BrevoEmailSender implements EmailSender {
  /// [senderEmail] must be on a domain authenticated with Brevo (DKIM, SPF,
  /// DMARC); without those records Brevo still accepts the send but delivery
  /// lands in spam.
  BrevoEmailSender({
    required String apiKey,
    required String senderEmail,
    http.Client? client,
    Duration timeout = const Duration(seconds: 10),
  }) : _apiKey = apiKey,
       _senderEmail = senderEmail,
       _client = client ?? http.Client(),
       _timeout = timeout;

  static final Uri _endpoint = Uri.parse('https://api.brevo.com/v3/smtp/email');

  static const String senderName = 'London Bus Tracker';

  final String _apiKey;
  final String _senderEmail;
  final http.Client _client;
  final Duration _timeout;

  @override
  Future<void> sendAlert(
    Session session, {
    required String email,
    required String subject,
    required String text,
  }) {
    final html =
        '<pre style="font-family: ui-monospace, monospace; '
        'white-space: pre-wrap;">${const HtmlEscape().convert(text)}</pre>';
    return _send(to: email, subject: subject, text: text, html: html);
  }

  Future<void> _send({
    required String to,
    required String subject,
    required String text,
    required String html,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            _endpoint,
            headers: {
              'api-key': _apiKey,
              'content-type': 'application/json',
              'accept': 'application/json',
            },
            body: jsonEncode({
              'sender': {'name': senderName, 'email': _senderEmail},
              'to': [
                {'email': to},
              ],
              'subject': subject,
              'textContent': text,
              'htmlContent': html,
            }),
          )
          .timeout(_timeout);
    } on Exception catch (e) {
      // The runtime type only: "safe today" is how bodies end up in logs.
      throw EmailSendException('no response from Brevo (${e.runtimeType}).');
    }

    // 201 is sent, 202 is scheduled.
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw EmailSendException('Brevo answered HTTP ${response.statusCode}.');
    }
  }
}
