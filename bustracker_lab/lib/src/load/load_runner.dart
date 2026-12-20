import 'dart:math' as math;

import 'package:bustracker_lab/src/load/load_metrics.dart';
import 'package:bustracker_lab/src/load/load_plan.dart';
import 'package:bustracker_lab/src/load/load_transport.dart';
import 'package:bustracker_lab/src/load/process_sampler.dart';
import 'package:bustracker_lab/src/load/sim_client.dart';

/// Runs [plan] against [transport], reporting each step through [onStep]
/// as it ends, and returns every step's result.
///
/// Each client opens a live stream over a phone-sized z15 viewport, asks
/// once for the stops on its map and its ten nearest, then every
/// [LoadPlan.pollEvery] asks for its nearest stop's arrivals and for all
/// ten, and searches now and then. A client whose stream fails opens
/// another after the server's retry-after, or [LoadPlan.retryAfter].
Future<List<LoadStepResult>> runLoad({
  required LoadTransport transport,
  required LoadPlan plan,
  ProcessSampler? sampler,
  void Function(String line)? log,
  void Function(LoadStepResult result)? onStep,
  math.Random? random,
}) async {
  final out = log ?? (_) {};
  final rng = random ?? math.Random(1);
  final clients = <SimClient>[];
  final results = <LoadStepResult>[];
  final clock = Stopwatch()..start();
  String at() => '[${(clock.elapsedMilliseconds / 1000).toStringAsFixed(0)}s]';

  try {
    for (final target in plan.steps) {
      final metrics = LoadMetrics();
      for (final client in clients) {
        client.metrics = metrics;
      }
      await sampler?.start();
      final stepClock = Stopwatch()..start();
      final joining = target - clients.length;
      out('${at()} step: $target clients ($joining joining)');
      if (joining > 0) {
        final gap = plan.ramp * (1 / joining);
        for (var i = 0; i < joining; i++) {
          final client = SimClient(
            ip: loadClientIp(clients.length),
            transport: transport,
            plan: plan,
            random: math.Random(rng.nextInt(1 << 31)),
          )..metrics = metrics;
          clients.add(client);
          client.start();
          if (gap > Duration.zero) await Future<void>.delayed(gap);
        }
      }
      await Future<void>.delayed(plan.hold);
      metrics.openAtEnd = clients.where((c) => c.streaming).length;
      final result = LoadStepResult(
        clients: clients.length,
        elapsed: stepClock.elapsed,
        metrics: metrics,
        process: await sampler?.stop(),
      );
      results.add(result);
      out('${at()} step done: $target clients');
      onStep?.call(result);
    }
  } finally {
    for (final client in clients) {
      await client.stop();
    }
  }
  return results;
}
