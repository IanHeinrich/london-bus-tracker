import 'dart:async';

import 'package:bustracker_lab/src/capture/capture_http.dart';
import 'package:bustracker_lab/src/capture/error_log.dart';

/// The ping URL [base] with [segment] added to its path, its query kept;
/// as it is, less any trailing slash, for an empty [segment].
Uri healthcheckPingUrl(Uri base, String segment) => base.replace(
  pathSegments: [
    for (final s in base.pathSegments)
      if (s.isNotEmpty) s,
    if (segment.isNotEmpty) segment,
  ],
);

/// The parts of the ping URL [url] that identify the check, to redact from
/// logs: the URL without its query, and the query. Empty for none.
List<String> healthcheckSecrets(String? url) {
  if (url == null) return const [];
  final uri = Uri.parse(url);
  return [
    '${uri.scheme}://${uri.authority}${healthcheckPingUrl(uri, '').path}',
    uri.query,
  ];
}

/// The healthchecks.io-style pings, sent without waiting for them.
class Healthcheck {
  Healthcheck(this._http, this._log, String? url)
    : _base = url == null ? null : Uri.parse(url);

  final CaptureHttp _http;
  final CaptureLog _log;
  final Uri? _base;
  final _pending = <Future<void>>{};

  bool get enabled => _base != null;

  /// GETs the ping URL with the path segment [segment] added, such as
  /// `start` or `fail`. A failure is logged by its type alone, as an
  /// exception's message may quote the URL, and otherwise ignored.
  void ping(String segment) {
    final base = _base;
    if (base == null) return;
    final what = segment.isEmpty ? 'ping' : '$segment ping';
    Future<void> ping() async {
      try {
        final response = await _http.get(healthcheckPingUrl(base, segment));
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw HttpStatusException(response.statusCode);
        }
      } on HttpStatusException catch (e) {
        _log.warn('healthcheck: $what failed: HTTP ${e.code}');
      } on Object catch (e, stack) {
        // An Error is a bug, not a failed ping: its stack says where.
        _log.warn(
          'healthcheck: $what failed: ${e.runtimeType}'
          '${e is Error ? '\n$stack' : ''}',
        );
      }
    }

    final pending = ping();
    _pending.add(pending);
    unawaited(pending.whenComplete(() => _pending.remove(pending)));
  }

  /// Completes when every ping sent has answered or failed.
  Future<void> flush() => Future.wait(_pending.toList());
}
