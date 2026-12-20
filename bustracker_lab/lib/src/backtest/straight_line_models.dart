import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/error_summary.dart';
import 'package:bustracker_lab/src/backtest/tracks.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// The straight-line models, in report order.
///
/// These are lab baselines, not shipping code: they show what projecting
/// onto the route line gains.
const List<String> straightLineModels = [
  holdLastModel,
  constantVelocityModel,
  smoothedSpeedModel,
];

const String holdLastModel = 'hold last fix';
const String constantVelocityModel = 'constant velocity (2 fixes)';
const String smoothedSpeedModel = 'smoothed speed (3 fixes)';

/// Faster than a London bus goes, so a fix that needs it is a GPS glitch.
const _maxPlausibleKmh = 100;

/// Scores the straight-line models on every vehicle in [tracks].
///
/// For each fix k from the third on, fixes k-2, k-1 and k predict fix k+1.
/// A prediction is skipped when the horizon is not in (0,
/// [maxHorizonSeconds]) s, when two of the three fixes share a time, or when
/// reaching fix k+1 needs more than 100 km/h.
///
/// Each vehicle is measured in a [LocalProjection] centred on its own fixes.
Map<String, List<ScoredPrediction>> scoreStraightLine(
  Map<String, List<CapturedFix>> tracks,
) {
  final errors = {for (final m in straightLineModels) m: <ScoredPrediction>[]};
  for (final fixes in tracks.values) {
    final projection = LocalProjection.around([
      for (final f in fixes) f.position,
    ]);
    final points = [for (final f in fixes) projection.toLocal(f.position)];
    for (var k = 2; k < fixes.length - 1; k++) {
      final t0 = fixes[k - 2].recordedAt;
      final t1 = fixes[k - 1].recordedAt;
      final t2 = fixes[k].recordedAt;
      final h = secondsBetween(t2, fixes[k + 1].recordedAt);
      final dt12 = secondsBetween(t1, t2);
      final dt01 = secondsBetween(t0, t1);
      if (!isScoredHorizon(h) || dt12 <= 0 || dt01 <= 0) continue;

      final p0 = points[k - 2];
      final p1 = points[k - 1];
      final p2 = points[k];
      final next = points[k + 1];
      if (p2.distanceTo(next) / h * 3.6 > _maxPlausibleKmh) continue;

      final vx = (p2.x - p1.x) / dt12;
      final vy = (p2.y - p1.y) / dt12;
      final d01 = p0.distanceTo(p1);
      final d12 = p1.distanceTo(p2);
      final v3 = (d01 + d12) / (dt01 + dt12);
      // Under a metre apart the heading is GPS noise, so the smoothed model
      // holds still.
      final ux = d12 > 1 ? (p2.x - p1.x) / d12 : 0.0;
      final uy = d12 > 1 ? (p2.y - p1.y) / d12 : 0.0;
      final predictions = {
        holdLastModel: p2,
        constantVelocityModel: LocalPoint(p2.x + vx * h, p2.y + vy * h),
        smoothedSpeedModel: LocalPoint(
          p2.x + ux * v3 * h,
          p2.y + uy * v3 * h,
        ),
      };
      predictions.forEach((model, p) {
        errors[model]!.add(ScoredPrediction(h, p.distanceTo(next)));
      });
    }
  }
  return errors;
}
