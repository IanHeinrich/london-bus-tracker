/// The cubic Hermite from [p0] to [p1] with tangents [m0] and [m1] (per
/// unit of [x]), at [x] from 0 to 1.
double hermite(double p0, double m0, double p1, double m1, double x) {
  final x2 = x * x;
  final x3 = x2 * x;
  return (2 * x3 - 3 * x2 + 1) * p0 +
      (x3 - 2 * x2 + x) * m0 +
      (3 * x2 - 2 * x3) * p1 +
      (x3 - x2) * m1;
}

/// 3x² − 2x³ for x clamped to [0, 1]: rises from 0 to 1 with zero slope
/// at both ends.
double smoothstep(double x) {
  if (x <= 0) return 0;
  if (x >= 1) return 1;
  return x * x * (3 - 2 * x);
}

/// A smooth max(0, [x]): 0 up to −[k], [x] from [k], and a parabola
/// between, so the slope rises from 0 to 1. Never below max(0, x).
double softPositive(double x, double k) {
  if (x >= k) return x;
  if (x <= -k) return 0;
  final u = x + k;
  return u * u / (4 * k);
}
