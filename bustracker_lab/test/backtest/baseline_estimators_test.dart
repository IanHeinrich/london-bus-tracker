import 'package:bustracker_core/bustracker_core.dart';
import 'package:bustracker_lab/src/backtest/baseline_estimators.dart';
import 'package:test/test.dart';

import '../support/estimation.dart';

void main() {
  AlongTrackEstimator feed(
    AlongTrackEstimator estimator,
    List<AlongTrackObservation> fixes,
  ) {
    fixes.forEach(estimator.observe);
    return estimator;
  }

  final estimators = <(String, AlongTrackEstimator Function())>[
    ('hold last fix', HoldLastEstimator.new),
    ('constant velocity', ConstantVelocityEstimator.new),
    ('smoothed speed', SmoothedSpeedEstimator.new),
  ];

  final moving = [fix(0, 0), fix(40, 160), fix(85, 300)];

  // Each case's predicted (s, v) for hold last fix, constant velocity and
  // smoothed speed, in that order, worked out by hand from the last three
  // fixes (t0, s0), (t1, s1) and (t2, s2) and the horizon h: hold = s2,
  // cv = s2 + max(0, (s2 - s1) / (t2 - t1)) * h,
  // smoothed = s2 + max(0, (s2 - s0) / (t2 - t0)) * h.
  for (final (name, fixes, seconds, expected) in [
    (
      'three fixes, predicting 45 s ahead',
      moving,
      130,
      [(300.0, 0.0), (440.0, 140 / 45), (458.8235294117647, 300 / 85)],
    ),
    (
      'a fourth fix slides the window, predicting 60 s ahead',
      [...moving, fix(130, 470)],
      190,
      [
        (470.0, 0.0),
        (696.6666666666666, 170 / 45),
        (676.6666666666667, 310 / 90),
      ],
    ),
    (
      'a last fix 20 m behind: constant velocity clamps to zero, smoothed '
          'speed still sees net progress',
      [fix(0, 0), fix(45, 200), fix(90, 180)],
      135,
      [(180.0, 0.0), (180.0, 0.0), (270.0, 2.0)],
    ),
    (
      'one fix holds',
      [fix(0, 100)],
      45,
      [(100.0, 0.0), (100.0, 0.0), (100.0, 0.0)],
    ),
    (
      'two fixes give smoothed speed both',
      [fix(0, 0), fix(45, 150)],
      90,
      [(150.0, 0.0), (300.0, 150 / 45), (300.0, 150 / 45)],
    ),
    // The baselines always use the raw s0, s1, s2; only the backtest's
    // scorer skips a target fix more than 50 m behind.
    (
      'a fix 100 m back keeps the history',
      [fix(0, 1000), fix(45, 900), fix(90, 1000)],
      135,
      [(1000.0, 0.0), (1100.0, 100 / 45), (1000.0, 0.0)],
    ),
    (
      'a fix behind stays in the window',
      [...moving, fix(130, 200)],
      175,
      [(200.0, 0.0), (200.0, 0.0), (220.0, 40 / 90)],
    ),
  ]) {
    group(name, () {
      for (final (i, (estimator, create)) in estimators.indexed) {
        test(estimator, () {
          final e = feed(create(), fixes).estimateAt(at(seconds))!;
          expect((e.s, e.v), expected[i]);
        });
      }
    });
  }

  test('the heuristic sigma grows with time since the last fix', () {
    final estimator = feed(ConstantVelocityEstimator(), moving);
    final atFix = estimator.estimateAt(at(85))!.sigmaS;
    final later = estimator.estimateAt(at(130))!.sigmaS;
    expect(atFix, greaterThan(0));
    expect(later, greaterThan(atFix));
  });
}
