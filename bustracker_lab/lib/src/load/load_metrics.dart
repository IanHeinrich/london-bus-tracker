import 'package:bustracker_lab/src/load/process_sampler.dart';

/// What one step measured.
class LoadStepResult {
  LoadStepResult({
    required this.clients,
    required this.elapsed,
    required this.metrics,
    this.process,
  });

  /// Clients running in the step.
  final int clients;

  /// How long the step ran, its ramp included.
  final Duration elapsed;

  /// What the clients saw.
  final LoadMetrics metrics;

  /// What the server process used, when one was watched.
  final ProcessUse? process;
}

/// Counts and timings the simulated clients report during one step.
class LoadMetrics {
  /// Streams that sent their first snapshot.
  int streamsOpened = 0;

  /// Streams refused or failed before their first snapshot, by error type.
  final Map<String, int> streamFailures = {};

  /// Streams that failed after their first snapshot, by error type.
  final Map<String, int> streamDrops = {};

  /// Milliseconds from opening a stream to its first snapshot.
  final List<int> firstSnapshotMs = [];

  /// Milliseconds from each delta's server time to its arrival.
  final List<int> deltaLatencyMs = [];

  /// Snapshots received, first ones included.
  int snapshots = 0;

  /// Buses listed across every update received.
  int vehicles = 0;

  /// Milliseconds per call, by `endpoint.method`, for those that answered.
  final Map<String, List<int>> callMs = {};

  /// Failed calls, by `endpoint.method: error type`.
  final Map<String, int> callErrors = {};

  /// Streams open at the end of the step.
  int openAtEnd = 0;
}

/// The [q] quantile of [values] (0 to 1), nearest rank; null when empty.
int? percentile(List<int> values, double q) {
  if (values.isEmpty) return null;
  final sorted = [...values]..sort();
  final rank = (q * sorted.length).ceil().clamp(1, sorted.length);
  return sorted[rank - 1];
}
