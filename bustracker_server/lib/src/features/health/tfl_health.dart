import 'package:bustracker_server/src/common/clock.dart';

/// Whether TfL requests are succeeding, for the health watcher: the
/// outcome of each request is noted as it ends.
class TflHealth {
  TflHealth({DateTime Function()? clock}) : _clock = clock ?? utcNow;

  /// The process's record. Tests replace it with one on a fake clock.
  static TflHealth shared = TflHealth();

  final DateTime Function() _clock;

  DateTime? _failingSince;
  DateTime? _lastFailureAt;
  int _failures = 0;

  /// When the first failure since the last success came; null while the
  /// last request succeeded, or before any failed.
  DateTime? get failingSince => _failingSince;

  /// When a request last failed; null if none has.
  DateTime? get lastFailureAt => _lastFailureAt;

  /// Failures since the last success.
  int get failures => _failures;

  /// A request got a usable answer.
  void noteSuccess() {
    _failingSince = null;
    _failures = 0;
  }

  /// A request failed: no answer, an error status or a body not JSON.
  void noteFailure() {
    final now = _clock();
    _failingSince ??= now;
    _lastFailureAt = now;
    _failures++;
  }
}
