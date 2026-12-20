import 'package:bustracker_lab/src/util/lat_lon_box.dart';

/// How the simulated clients behave, and how long each step lasts.
class LoadPlan {
  const LoadPlan({
    required this.steps,
    this.hold = const Duration(minutes: 2),
    this.ramp = const Duration(seconds: 15),
    this.pollEvery = const Duration(seconds: 30),
    this.searchEvery = const Duration(minutes: 3),
    this.retryAfter = const Duration(seconds: 30),
    this.area = centralLondon,
  });

  /// The number of clients at each step, rising: those already running
  /// stay, the rest join over [ramp].
  final List<int> steps;

  /// How long each step runs once its clients have joined.
  final Duration hold;

  /// How long a step's new clients take to join, spread evenly.
  final Duration ramp;

  /// How often each client asks for its stop, and for its Nearby stops
  /// when the server gives no `refreshSeconds`.
  final Duration pollEvery;

  /// About how often each client searches.
  final Duration searchEvery;

  /// How long a client whose stream failed waits before opening another,
  /// unless the server said how long: the app's longest retry delay.
  final Duration retryAfter;

  /// Where the clients' maps are centred.
  final LatLonBox area;

  /// Oxford Circus to Westminster, and a little either side.
  static const LatLonBox centralLondon = LatLonBox(
    51.498,
    -0.150,
    51.518,
    -0.120,
  );
}
