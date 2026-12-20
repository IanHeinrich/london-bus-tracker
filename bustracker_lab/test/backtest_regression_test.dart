import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/bustracker_lab.dart';
import 'package:test/test.dart';

import 'support/fixtures.dart';

/// The shipping Kalman filter's median error at the next fix, along route
/// 73 over the committed fixture, must stay at or below this many metres.
///
/// Measured on 2026-12-06 by scoring this fixture exactly as below, with
/// bustracker_core's default KalmanParameters (q 0.02, r 50, the defaults
/// tuned with `backtest --tune`): median 68.0 m over 143 predictions, against
/// constant velocity's 72.5 m. The full capture gives the same, as the
/// fixture holds every route 73 row. The threshold leaves 4 m, about 6%,
/// over the measured median. Re-measure when core's defaults change.
const double medianThresholdMetres = 72;

void main() {
  final inputs = BacktestInputs.read(
    pollsPath: fixture('polls_route73.jsonl'),
    outboundPath: fixture('line73_seq_outbound.json'),
    inboundPath: fixture('line73_seq_inbound.json'),
  );
  final placement = placeOnLine(inputs.tracks, line: '73', lines: inputs.lines);
  final shipping = kalmanModel(const KalmanParameters());
  final constantVelocity = alongLineModels().firstWhere(
    (m) => m.name == constantVelocityModel,
  );
  final errors = scoreAlongLine(placement, [shipping, constantVelocity]);
  final kalman = ErrorSummary.of(errors[shipping.name]!);
  final baseline = ErrorSummary.of(errors[constantVelocity.name]!);

  test('the shipping estimator median error stays under the threshold', () {
    expect(kalman.median, lessThanOrEqualTo(medianThresholdMetres));
  });

  test('the shipping estimator is no worse than constant velocity', () {
    expect(kalman.median, lessThanOrEqualTo(baseline.median!));
  });
}
