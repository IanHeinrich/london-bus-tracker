import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

/// Long enough for BODS's all-London document, about 6 MB, on a slow link.
const _defaultTimeout = Duration(seconds: 30);

/// Several times the largest body seen (BODS's all-London SIRI-VM, about
/// 6 MB unzipped), so only a runaway answer is cut off.
const _defaultMaxBodyBytes = 64 << 20;

/// How long an unused connection is kept: longer than the 15 s between
/// BODS polls, so each poll reuses the last one's connection.
const _idleTimeout = Duration(seconds: 60);

/// A finished HTTP response: its status and its body, already decompressed.
class CaptureResponse {
  const CaptureResponse(this.statusCode, this.body);

  final int statusCode;
  final List<int> body;
}

/// The HTTP boundary the capture polls the feeds through.
abstract interface class CaptureHttp {
  /// GETs [url]. Throws on a transport failure or a timeout.
  Future<CaptureResponse> get(Uri url);

  /// Releases the client's connections.
  void close();
}

/// [CaptureHttp] over `dart:io`'s [HttpClient], which asks for gzip and
/// decompresses on its own.
class IoCaptureHttp implements CaptureHttp {
  /// Creates a client that gives up on a request after [timeout] and on a
  /// body larger than [maxBodyBytes].
  IoCaptureHttp({
    this.timeout = _defaultTimeout,
    this.maxBodyBytes = _defaultMaxBodyBytes,
  }) : _client = HttpClient()
         ..userAgent = 'bustracker-lab-capture'
         ..connectionTimeout = timeout
         ..idleTimeout = _idleTimeout;

  final HttpClient _client;

  /// The longest a whole request, body included, may take.
  final Duration timeout;

  /// The largest body read before the request is abandoned.
  final int maxBodyBytes;

  @override
  Future<CaptureResponse> get(Uri url) async {
    HttpClientRequest? request;
    Future<CaptureResponse> fetch() async {
      final opened = request = await _client.getUrl(url);
      final response = await opened.close();
      final body = BytesBuilder(copy: false);
      await for (final chunk in response) {
        body.add(chunk);
        if (body.length > maxBodyBytes) {
          opened.abort();
          throw const HttpException('body too large');
        }
      }
      return CaptureResponse(response.statusCode, body.takeBytes());
    }

    try {
      return await fetch().timeout(timeout);
    } on TimeoutException {
      request?.abort();
      rethrow;
    }
  }

  @override
  void close() => _client.close(force: true);
}

final _keyParameter = RegExp(r'((?:api_key|app_key|\bkey)=)[^&\s#]*');

/// [text] with every one of [secrets] and every `api_key`, `app_key` or
/// `key` query value replaced, safe to log.
String redactSecrets(String text, Iterable<String?> secrets) {
  var out = text;
  for (final secret in secrets) {
    if (secret != null && secret.isNotEmpty) {
      out = out.replaceAll(secret, 'REDACTED');
    }
  }
  return out.replaceAllMapped(_keyParameter, (m) => '${m[1]}REDACTED');
}
