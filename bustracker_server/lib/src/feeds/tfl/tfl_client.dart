import 'dart:async';
import 'dart:convert';

import 'package:bustracker_server/src/features/health/tfl_health.dart';
import 'package:bustracker_server/src/feeds/feed_request_exception.dart';
import 'package:http/http.dart' as http;

/// GET requests to the TfL Unified API, paced and with the key kept out of
/// every error.
///
/// Shared by the TfL adapters (network, arrivals and cameras) so the pacing
/// is per process rather than per adapter: TfL's limit is per key.
class TflClient {
  TflClient(
    this._http, {
    String? appKey,
    this.minInterval = defaultMinInterval,
    Uri? baseUri,
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
  }) : _appKey = (appKey == null || appKey.isEmpty) ? null : appKey,
       _baseUri = baseUri ?? defaultBaseUri,
       _clock = clock ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed;

  static final Uri defaultBaseUri = Uri.parse('https://api.tfl.gov.uk');

  /// 300 requests a minute, well under the key's 500.
  static const Duration defaultMinInterval = Duration(milliseconds: 200);

  static const Duration _timeout = Duration(seconds: 30);

  static const String _appKeyParameter = 'app_key';

  final http.Client _http;
  final String? _appKey;
  final Uri _baseUri;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;

  /// The least time between the starts of two requests.
  final Duration minInterval;

  DateTime? _nextSlot;

  /// The decoded JSON body at [pathSegments] under the API root.
  ///
  /// Throws [TflRequestException] for a transport failure, a non-200 status
  /// or a body that is not JSON.
  ///
  /// Every request's outcome goes to [TflHealth.shared]. A 404 (an id TfL
  /// does not know) is TfL answering, so it counts as a success; a
  /// transport failure or timeout, any other error status (5xx, 429, a
  /// refused key) or a body that is not JSON counts as a failure.
  Future<Object?> getJson(List<String> pathSegments) async {
    final url = _baseUri.replace(
      pathSegments: [..._baseUri.pathSegments, ...pathSegments],
      queryParameters: _appKey == null ? null : {_appKeyParameter: _appKey},
    );
    await _waitForSlot();
    final http.Response response;
    try {
      response = await _http.get(url).timeout(_timeout);
    } on Exception catch (e) {
      TflHealth.shared.noteFailure();
      // Only the type: a ClientException's text quotes the URL, key and all.
      throw TflRequestException(
        'request failed (${e.runtimeType})',
        url: redactQuery(url, _appKeyParameter),
      );
    }
    if (response.statusCode != 200) {
      if (response.statusCode == 404) {
        TflHealth.shared.noteSuccess();
      } else {
        TflHealth.shared.noteFailure();
      }
      throw TflRequestException(
        'HTTP ${response.statusCode}',
        url: redactQuery(url, _appKeyParameter),
        statusCode: response.statusCode,
      );
    }
    final Object? body;
    try {
      body = jsonDecode(response.body);
    } on FormatException {
      TflHealth.shared.noteFailure();
      throw TflRequestException(
        'body is not JSON',
        url: redactQuery(url, _appKeyParameter),
      );
    }
    TflHealth.shared.noteSuccess();
    return body;
  }

  /// Reserves the next free slot synchronously, so concurrent callers are
  /// spaced too, then waits for it.
  Future<void> _waitForSlot() async {
    final now = _clock();
    final next = _nextSlot;
    final slot = next == null || next.isBefore(now) ? now : next;
    _nextSlot = slot.add(minInterval);
    final wait = slot.difference(now);
    if (wait > Duration.zero) await _delay(wait);
  }
}

/// A TfL request that did not produce a usable JSON body.
class TflRequestException extends FeedRequestException {
  const TflRequestException(
    super.message, {
    required super.url,
    super.statusCode,
  });
}
