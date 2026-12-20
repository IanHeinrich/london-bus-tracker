import 'package:bustracker_core/src/estimation/along_track_estimator.dart';
import 'package:bustracker_core/src/estimation/kalman_along_track_estimator.dart';
import 'package:test/test.dart';

import 'estimation_test_support.dart';

void main() {
  final moving = [fix(0, 0), fix(45, 150), fix(90, 300)];

  KalmanAlongTrackEstimator fed() {
    final estimator = KalmanAlongTrackEstimator();
    moving.forEach(estimator.observe);
    return estimator;
  }

  test('has no estimate before any observation', () {
    expect(KalmanAlongTrackEstimator().estimateAt(at(0)), isNull);
  });

  test('has no estimate after reset', () {
    final estimator = fed()..reset();
    expect(estimator.estimateAt(at(135)), isNull);
  });

  test('ignores duplicate and out-of-order observations', () {
    final estimator = fed();
    final before = estimator.estimateAt(at(135));
    estimator
      ..observe(fix(90, 999))
      ..observe(fix(60, 500))
      ..observe(fix(0, 0));
    expect(estimator.estimateAt(at(135)), before);
  });

  test('a time before the last fix gives the estimate at that fix', () {
    final estimator = fed();
    final atFix = estimator.estimateAt(at(90))!;
    expect(estimator.estimateAt(at(60)), atFix);
    expect(atFix.asOf, at(90));
  });

  test('holds position beyond the 300 s horizon', () {
    final estimator = fed();
    final before = estimator.estimateAt(at(90 + 299))!;
    final horizon = estimator.estimateAt(at(90 + 300))!;
    final far = estimator.estimateAt(at(90 + 3600))!;
    expect(horizon.s, greaterThanOrEqualTo(before.s));
    expect(far.s, horizon.s);
    expect(far.sigmaS, horizon.sigmaS);
    expect(far.v, 0);
    expect(far.asOf, at(90 + 3600));
  });

  test('the horizon is configurable', () {
    const limits = EstimatorLimits(maxHorizon: Duration(seconds: 60));
    final estimator = KalmanAlongTrackEstimator(limits: limits);
    moving.forEach(estimator.observe);
    expect(
      estimator.estimateAt(at(90 + 600))!.s,
      estimator.estimateAt(at(90 + 60))!.s,
    );
  });

  test('never predicts backwards between fixes', () {
    final estimator = fed();
    var previous = estimator.estimateAt(at(90))!;
    for (var t = 91; t <= 90 + 400; t++) {
      final e = estimator.estimateAt(at(t))!;
      expect(e.v, greaterThanOrEqualTo(0));
      expect(e.s, greaterThanOrEqualTo(previous.s));
      previous = e;
    }
  });
}
