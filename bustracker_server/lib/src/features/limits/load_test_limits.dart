import 'dart:io';

import 'package:serverpod/serverpod.dart';

/// A development-only switch for load tests: multiplies every per-client
/// limit, so many simulated clients can run from one machine, and logs the
/// TfL budget's use once a minute. The process-wide stream cap and the TfL
/// budget itself stay as they are.
///
/// Set [environmentKey] to a whole number above 1. Honoured only when the
/// server runs in development; in any other run mode it is ignored.
abstract final class LoadTestLimits {
  /// The environment variable naming the factor.
  static const String environmentKey = 'BUSTRACKER_LOAD_TEST_LIMIT_FACTOR';

  /// This process's factor: 1 unless the server runs in development with
  /// [environmentKey] set. Read once, when first asked.
  static final int factor = () {
    final runMode = _runMode();
    final asked = Platform.environment[environmentKey];
    final factor = factorFor(
      runMode: runMode,
      environment: Platform.environment,
    );
    if (asked != null && factor == 1) {
      stderr.writeln('$environmentKey=$asked ignored in $runMode mode.');
    } else if (factor > 1) {
      stderr.writeln(
        '$environmentKey: per-client limits multiplied by $factor for a '
        'load test.',
      );
    }
    return factor;
  }();

  /// Whether this process runs with relaxed per-client limits.
  static bool get enabled => factor > 1;

  /// The factor [environment] asks for under [runMode]: 1 in any mode but
  /// development, and for anything but a whole number above 1.
  static int factorFor({
    required String runMode,
    required Map<String, String> environment,
  }) {
    if (runMode != ServerpodRunMode.development) return 1;
    final asked = int.tryParse(environment[environmentKey]?.trim() ?? '');
    return asked == null || asked < 1 ? 1 : asked;
  }
}

/// The run mode, or production when there is no server to ask, so the
/// switch fails closed.
String _runMode() {
  try {
    return Serverpod.instance.runMode;
  } on StateError {
    return ServerpodRunMode.production;
  }
}
