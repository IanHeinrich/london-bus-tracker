import 'dart:async';

import 'package:bustracker_server/src/features/limits/client_key.dart';
import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/limits/load_test_limits.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';
import 'package:test/test.dart';

import '../support/fake_clock.dart';
import '../support/shared_state.dart';
import '../test_tools/serverpod_test_tools.dart';

const _asked = {LoadTestLimits.environmentKey: '3'};

void main() {
  withServerpod('Given the load-test switch on the per-client limits', (
    sessionBuilder,
    endpoints,
  ) {
    late FakeClock clock;

    /// The process's limits as the switch would build them under [runMode]
    /// with [environment].
    ///
    /// The run mode and the environment are given rather than read: the
    /// process's own are fixed for the test run (Serverpod is always there,
    /// in test mode), so the fail-closed path for a process with no
    /// Serverpod, which treats it as production, cannot be reached from
    /// here; it behaves as the production case.
    void startIn(
      String runMode, {
      Map<String, String> environment = _asked,
    }) {
      ClientLimits.shared = ClientLimits(
        clock: clock.call,
        addressOf: (_) => const ClientAddress(clientIp: '203.0.113.5'),
        factor: LoadTestLimits.factorFor(
          runMode: runMode,
          environment: environment,
        ),
      );
    }

    setUp(() {
      clock = FakeClock(DateTime.utc(2026, 12, 12, 9));
      resetSharedState(clock: clock, delay: neverTimesOut);
    });

    /// Makes [count] ordinary calls from the one client.
    Future<void> calls(int count) async {
      for (var i = 0; i < count; i++) {
        await endpoints.live.lineVehicles(sessionBuilder, '73');
      }
    }

    final refused = throwsA(isA<RateLimitedException>());

    test(
      'when the server runs in production, staging or test then the switch '
      'is ignored and a client is refused after its ordinary burst',
      () async {
        for (final mode in [
          ServerpodRunMode.production,
          ServerpodRunMode.staging,
          ServerpodRunMode.test,
        ]) {
          startIn(mode);

          await calls(Limits.calls.burst);

          await expectLater(calls(1), refused, reason: mode);
        }
      },
    );

    test('when the server runs in development then a client may make the '
        'asked multiple of its burst before it is refused', () async {
      startIn(ServerpodRunMode.development);

      await calls(Limits.calls.burst * 3);

      await expectLater(calls(1), refused);
    });

    test('when the switch is unset or not a whole number then development '
        'keeps the ordinary limits', () async {
      for (final environment in [
        <String, String>{},
        {LoadTestLimits.environmentKey: 'lots'},
        {LoadTestLimits.environmentKey: '0'},
      ]) {
        startIn(ServerpodRunMode.development, environment: environment);

        await calls(Limits.calls.burst);

        await expectLater(calls(1), refused, reason: '$environment');
      }
    });
  });
}
