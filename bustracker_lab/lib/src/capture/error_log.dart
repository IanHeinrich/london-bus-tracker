import 'package:bustracker_lab/src/capture/capture_http.dart';
import 'package:bustracker_lab/src/capture/capture_options.dart';
import 'package:bustracker_lab/src/capture/healthcheck.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// An answer other than 200, counted and logged by its status alone.
class HttpStatusException implements Exception {
  const HttpStatusException(this.code);

  final int code;
}

/// The shortest gap between two log lines for the same error of a feed,
/// unless the caller gives another.
const defaultErrorLogWindow = Duration(minutes: 1);

/// The shortest gap between two log lines for the same error of a traffic
/// source or a route request.
const sourceErrorLogWindow = Duration(hours: 1);

/// Error types counted separately in an hour, and log entries kept; past
/// this, a run of novel errors cannot grow the manifest or the memory
/// without bound.
const _maxErrorTypes = 50;

/// The longest error detail logged: enough for an exception's message, not
/// a whole response body.
const _maxDetailChars = 160;

/// The capture's log: every line stamped and stripped of the keys, errors
/// counted per hour and rate-limited per type.
class CaptureLog {
  CaptureLog(this._env, CaptureOptions options)
    : _secrets = [
        options.bodsApiKey,
        options.tflAppKey,
        options.tomTomApiKey,
        options.healthcheckUrl,
        ...healthcheckSecrets(options.healthcheckUrl),
      ];

  final CaptureEnvironment _env;
  final List<String?> _secrets;

  // Insertion-ordered so the least recently logged entry is evicted first.
  final _logged = <String, _ErrorLogEntry>{};
  final _stackLogged = <String>{};

  void info(String message) =>
      _env.info('${isoUtc(_env.clock())} ${redact(message)}');

  void warn(String message) =>
      _env.warn('${isoUtc(_env.clock())} ${redact(message)}');

  /// [text] with every key and the ping URL taken out.
  String redact(String text) => redactSecrets(text, _secrets);

  /// Counts [error] from [feed] in [errors], an hour's counts, and logs it
  /// unless the same feed and type was logged less than [window] ago.
  ///
  /// The capture catches everything a poll throws, so that one bad answer
  /// cannot stop it. An [Error] there is a bug rather than a feed failure,
  /// so the first of each type is logged with its [stack].
  void error(
    Map<String, int> errors,
    String feed,
    Object error,
    StackTrace? stack, {
    Duration window = defaultErrorLogWindow,
  }) {
    final (type, detail) = switch (error) {
      HttpStatusException(:final code) => ('HTTP $code', 'HTTP $code'),
      _ => (error.runtimeType.toString(), redact(error.toString())),
    };
    final key = '$feed $type';
    if (errors.containsKey(key) || errors.length < _maxErrorTypes) {
      errors[key] = (errors[key] ?? 0) + 1;
    } else {
      errors['other'] = (errors['other'] ?? 0) + 1;
    }

    final now = _env.clock();
    final entry = _logged[key];
    if (entry != null && now.difference(entry.loggedAt) < window) {
      entry.suppressed++;
      return;
    }
    final more = entry == null || entry.suppressed == 0
        ? ''
        : ' (${entry.suppressed} more since ${isoUtc(entry.loggedAt)})';
    final trimmed = detail.length > _maxDetailChars
        ? '${detail.substring(0, _maxDetailChars)}...'
        : detail;
    final trace = error is Error && stack != null && _stackLogged.add(key)
        ? '\n$stack'
        : '';
    warn('$feed: $trimmed$more$trace');
    if (_logged.length >= _maxErrorTypes && entry == null) {
      _logged.remove(_logged.keys.first);
    }
    _logged[key] = _ErrorLogEntry(now);
  }
}

class _ErrorLogEntry {
  _ErrorLogEntry(this.loggedAt);

  final DateTime loggedAt;
  var suppressed = 0;
}
