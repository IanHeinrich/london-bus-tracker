import 'dart:math' as math;

/// How far a stop is from the rider: "10 m" at least and to the nearest
/// 10 m under a kilometre, then "1.2 km".
String stopDistanceText(double metres) =>
    _text(math.max(10, _nearest(10, metres)), metres);

/// How far a traffic camera is along a route: "40 m", "400 m", "1.2 km"; to
/// the nearest 10 m under 100 m and the nearest 50 m under a kilometre.
String cameraDistanceText(double metres) {
  final ahead = math.max(0.0, metres);
  return _text(_nearest(ahead < 100 ? 10 : 50, ahead), ahead);
}

int _nearest(int step, double metres) => (metres / step).round() * step;

/// [rounded], in metres until it comes to a kilometre, then [metres] in
/// kilometres to one place.
String _text(int rounded, double metres) =>
    rounded < 1000 ? '$rounded m' : '${(metres / 1000).toStringAsFixed(1)} km';
