import 'dart:math' as math;

import 'package:bustracker_core/src/estimation/kalman_along_track_estimator.dart';
import 'package:test/test.dart';

import 'estimation_test_support.dart';

void main() {
  // Irregular gaps around the measured 45 s cadence.
  const gaps = [40, 50, 45, 60, 35];

  /// Fix times for [count] fixes starting at [start], using [gaps] in turn.
  List<int> times(int count, {int start = 0}) {
    final out = [start];
    while (out.length < count) {
      out.add(out.last + gaps[out.length % gaps.length]);
    }
    return out;
  }

  test('with one fix it holds, with wide and growing uncertainty', () {
    final kf = KalmanAlongTrackEstimator()..observe(fix(0, 1000));
    final now = kf.estimateAt(at(0))!;
    final later = kf.estimateAt(at(45))!;
    expect(later.s, 1000);
    expect(later.v, 0);
    expect(
      now.sigmaS,
      closeTo(const KalmanParameters().measurementSigma, 1e-9),
    );
    expect(later.sigmaS, greaterThan(300));
  });

  test('a constant-speed series converges to the true speed', () {
    const speed = 5.0;
    final kf = KalmanAlongTrackEstimator();
    final sigmas = <double>[];
    for (final t in times(15)) {
      kf.observe(fix(t, 200 + speed * t));
      sigmas.add(kf.estimateAt(at(t))!.sigmaS);
    }
    final last = times(15).last;
    final e = kf.estimateAt(at(last))!;
    expect(e.v, closeTo(speed, 0.05));
    expect(e.s, closeTo(200 + speed * last, 1));
    expect(
      kf.estimateAt(at(last + 45))!.s,
      closeTo(200 + speed * 45 + speed * last, 3),
    );
    // Uncertainty at each fix shrinks from the wide start towards the
    // measurement noise.
    expect(sigmas[2], lessThan(sigmas[1]));
    expect(sigmas.last, lessThan(sigmas[2]));
    expect(sigmas.last, lessThan(const KalmanParameters().measurementSigma));
  });

  test('a stop (repeated identical s) drives the speed towards zero', () {
    final kf = KalmanAlongTrackEstimator();
    final moving = times(6);
    for (final t in moving) {
      kf.observe(fix(t, 6 * t.toDouble()));
    }
    final stopS = 6.0 * moving.last;
    final speeds = <double>[];
    for (final t in times(8, start: moving.last).skip(1)) {
      kf.observe(fix(t, stopS));
      speeds.add(kf.estimateAt(at(t))!.v);
    }
    for (var i = 1; i < speeds.length; i++) {
      expect(speeds[i], lessThanOrEqualTo(speeds[i - 1]));
    }
    expect(speeds.last, lessThan(0.5));
  });

  test('a fix behind the estimate moves it back, then never backwards', () {
    final kf = KalmanAlongTrackEstimator();
    for (final t in [0, 45, 90, 135]) {
      kf.observe(fix(t, 5.0 * t));
    }
    final before = kf.estimateAt(at(135))!;
    final predicted = kf.estimateAt(at(180))!;
    // 30 m behind the last fix: behind the estimate, but not a reset.
    kf.observe(fix(180, before.s - 30));
    final after = kf.estimateAt(at(180))!;
    expect(after.s, lessThan(predicted.s));
    expect(after.v, greaterThanOrEqualTo(0));
    var previous = after;
    for (var t = 181; t <= 600; t++) {
      final e = kf.estimateAt(at(t))!;
      expect(e.s, greaterThanOrEqualTo(previous.s));
      previous = e;
    }
  });

  test('a stationary bus with noisy fixes has near-zero mean bias', () {
    // 200 deterministic runs of 25 fixes at s = 1000 with 10 m Gaussian
    // noise. A filter that only ratchets forward ends about 19 m ahead.
    var sum = 0.0;
    var count = 0;
    for (var seed = 0; seed < 200; seed++) {
      final rng = math.Random(seed);
      final kf = KalmanAlongTrackEstimator();
      for (var i = 0; i < 25; i++) {
        final u1 = 1 - rng.nextDouble();
        final u2 = rng.nextDouble();
        final noise =
            10 * math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
        kf.observe(fix(i * 45, 1000 + noise));
        if (i >= 5) {
          sum += kf.estimateAt(at(i * 45))!.s - 1000;
          count++;
        }
      }
    }
    expect(sum / count, closeTo(0, 2));
  });

  test('resets on a jump of more than 50 m backwards', () {
    final kf = KalmanAlongTrackEstimator();
    for (final t in [0, 45, 90]) {
      kf.observe(fix(t, 5.0 * t));
    }
    kf.observe(fix(135, 390));
    final fresh = KalmanAlongTrackEstimator()..observe(fix(135, 390));
    expect(kf.estimateAt(at(135)), fresh.estimateAt(at(135)));
    expect(kf.estimateAt(at(180)), fresh.estimateAt(at(180)));
  });

  test('a steady 40 m per fix backwards series resets by its third fix', () {
    final kf = KalmanAlongTrackEstimator()
      ..observe(fix(0, 1000))
      ..observe(fix(45, 960))
      ..observe(fix(90, 920));
    final fresh = KalmanAlongTrackEstimator()..observe(fix(90, 920));
    expect(kf.estimateAt(at(90)), fresh.estimateAt(at(90)));
  });

  test('the predicted uncertainty follows the white-noise model', () {
    // Defaults q = 0.02, r = 50. After the first fix: P = diag(50², 10²).
    // At h = 45 s, Pss = 2500 + 100·45² + 0.02·45³/3 = 205607.5
    // (with 45³/2 it would be 205911.25, sigma 453.77).
    final kf = KalmanAlongTrackEstimator()..observe(fix(0, 1000));
    expect(kf.estimateAt(at(45))!.sigmaS, closeTo(453.43963214522836, 1e-9));
  });

  test('one update matches the hand-computed posterior', () {
    // Defaults q = 0.02, r = 50. Predicted at 45 s: s = 1000,
    // Pss = 205607.5, Psv = 100·45 + 0.02·45²/2 = 4520.25.
    // Innovation variance 205607.5 + 2500 = 208107.5.
    // Gains: ks = 205607.5 / 208107.5, kv = 4520.25 / 208107.5.
    // Posterior: s = 1000 + 150·ks, v = 150·kv, Pss = (1 - ks)·205607.5.
    final kf = KalmanAlongTrackEstimator()
      ..observe(fix(0, 1000))
      ..observe(fix(45, 1150));
    final e = kf.estimateAt(at(45))!;
    expect(e.s, closeTo(1148.198046682604, 1e-9));
    expect(e.v, closeTo(3.258111793183811, 1e-9));
    expect(e.sigmaS, closeTo(49.69876703410334, 1e-9));
  });

  test('the speed is clamped to maxSpeed', () {
    final kf =
        KalmanAlongTrackEstimator(
            parameters: const KalmanParameters(maxSpeed: 15),
          )
          ..observe(fix(0, 0))
          ..observe(fix(45, 2000));
    expect(kf.estimateAt(at(45))!.v, 15);
  });
}
