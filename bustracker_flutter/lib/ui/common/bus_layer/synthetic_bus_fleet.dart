import 'dart:math' as math;

import 'package:bustracker_flutter/ui/common/bus_layer/bus_marker.dart';
import 'package:bustracker_flutter/ui/common/bus_layer/bus_positions.dart';
import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// [count] made-up buses running up and down made-up routes across central
/// London, for stress-testing the bus layer
/// (`--dart-define=BUS_STRESS=500`).
///
/// Speeds, labels and states vary as a real fleet's do, and the same seed
/// gives the same fleet. Each frame places every bus by distance along its
/// route: `s = s0 + v·t`, back and forth between the ends.
class SyntheticBusFleet extends ChangeNotifier implements BusPositionsProvider {
  SyntheticBusFleet({required int count, int seed = 7}) {
    final random = math.Random(seed);
    final routeCount = (count ~/ 10).clamp(6, 60);
    for (var r = 0; r < routeCount; r++) {
      _routes.add(_Route.random(random, _labels[r % _labels.length]));
    }
    for (var i = 0; i < count; i++) {
      final route = _routes[random.nextInt(_routes.length)];
      final variant = _variant(random.nextDouble());
      _buses.add(
        _Bus(
          id: 'stress-$i',
          route: route,
          start: random.nextDouble() * 2 * route.length,
          speed: variant == BusVariant.stuck ? 0 : _speed(random),
          variant: variant,
          endsEarly: random.nextDouble() < 0.05,
        ),
      );
    }
  }

  /// Around Charing Cross: about 4 km across and 9 km top to bottom, so a
  /// phone at zoom 13 sees the whole fleet.
  static const _centre = LatLng(51.5074, -0.1278);
  static const _halfWidth = 2000.0;
  static const _halfHeight = 4400.0;
  static const _metresPerDegree = 111320.0;

  /// Real London route numbers, so badges come in realistic widths.
  static final _labels =
      ('1 4 8 9 11 12 15 19 22 23 24 25 29 38 43 55 59 68 73 74 87 88 91 94 '
              '98 134 139 148 159 168 171 176 188 205 211 236 242 243 253 341 '
              '390 453 476 C2 N29 N73 SL6 X68 RV1 7 10 14 30 46 52 63 76 100 '
              '133 149')
          .split(' ');

  final _routes = <_Route>[];
  final _buses = <_Bus>[];
  Duration? _startedAt;

  /// Mostly live, with a sprinkling of every other state.
  static BusVariant _variant(double roll) {
    if (roll < 0.70) return BusVariant.live;
    if (roll < 0.78) return BusVariant.night;
    if (roll < 0.84) return BusVariant.stale;
    if (roll < 0.89) return BusVariant.ghost;
    if (roll < 0.93) return BusVariant.stuck;
    if (roll < 0.97) return BusVariant.route;
    return BusVariant.routeAlt;
  }

  /// Metres per second: mostly London's 10 to 25 km/h, some crawling in
  /// traffic and some on a clear stretch.
  static double _speed(math.Random random) {
    final roll = random.nextDouble();
    if (roll < 0.15) return 0.5 + random.nextDouble() * 1.5;
    if (roll < 0.85) return 3 + random.nextDouble() * 4;
    return 7 + random.nextDouble() * 5;
  }

  @override
  bool get isAnimating => _buses.isNotEmpty;

  @override
  List<BusMarker> markersAt(Duration frameTime) {
    final startedAt = _startedAt ??= frameTime;
    final seconds = (frameTime - startedAt).inMicroseconds / 1e6;
    final cosLat = math.cos(_centre.latitudeInRad);
    return [for (final bus in _buses) bus.markerAt(seconds, cosLat)];
  }

  @override
  BusMarker? markerOf(String id, Duration frameTime) {
    for (final marker in markersAt(frameTime)) {
      if (marker.id == id) return marker;
    }
    return null;
  }

  @override
  AlongRoute? alongRouteNow(String plate) => null;
}

/// A polyline in metres east and north of the fleet centre.
class _Route {
  _Route(this.label, this.xs, this.ys) : cumulative = [0] {
    for (var i = 1; i < xs.length; i++) {
      final dx = xs[i] - xs[i - 1];
      final dy = ys[i] - ys[i - 1];
      cumulative.add(cumulative.last + math.sqrt(dx * dx + dy * dy));
    }
  }

  /// A wandering line of 8 to 14 stretches, each 250 to 700 m, turning up
  /// to 35° at each corner and bouncing off the fleet's edges.
  factory _Route.random(math.Random random, String label) {
    const w = SyntheticBusFleet._halfWidth;
    const h = SyntheticBusFleet._halfHeight;
    var x = (random.nextDouble() * 2 - 1) * w;
    var y = (random.nextDouble() * 2 - 1) * h;
    var bearing = random.nextDouble() * 2 * math.pi;
    final xs = [x];
    final ys = [y];
    final stretches = 8 + random.nextInt(7);
    for (var i = 0; i < stretches; i++) {
      final length = 250 + random.nextDouble() * 450;
      bearing += (random.nextDouble() * 2 - 1) * 35 * math.pi / 180;
      var nx = x + math.sin(bearing) * length;
      var ny = y + math.cos(bearing) * length;
      if (nx.abs() > w) {
        bearing = -bearing;
        nx = x + math.sin(bearing) * length;
      }
      if (ny.abs() > h) {
        bearing = math.pi - bearing;
        ny = y + math.cos(bearing) * length;
      }
      x = nx;
      y = ny;
      xs.add(x);
      ys.add(y);
    }
    return _Route(label, xs, ys);
  }

  final String label;
  final List<double> xs;
  final List<double> ys;

  /// Distance along the route at each point.
  final List<double> cumulative;

  double get length => cumulative.last;
}

class _Bus {
  _Bus({
    required this.id,
    required this.route,
    required this.start,
    required this.speed,
    required this.variant,
    required this.endsEarly,
  });

  final String id;
  final _Route route;

  /// Where along the out-and-back loop of twice the route length it starts.
  final double start;
  final double speed;
  final BusVariant variant;
  final bool endsEarly;

  /// The stretch it was on last frame: buses move little between frames,
  /// so the search starts here.
  int _segment = 0;

  BusMarker markerAt(double seconds, double cosLat) {
    final length = route.length;
    final loop = (start + speed * seconds) % (2 * length);
    final outbound = loop < length;
    final distance = outbound ? loop : 2 * length - loop;

    final cumulative = route.cumulative;
    var i = _segment.clamp(0, cumulative.length - 2);
    while (i < cumulative.length - 2 && distance > cumulative[i + 1]) {
      i++;
    }
    while (i > 0 && distance < cumulative[i]) {
      i--;
    }
    _segment = i;

    final span = cumulative[i + 1] - cumulative[i];
    final k = span == 0 ? 0.0 : (distance - cumulative[i]) / span;
    final dx = route.xs[i + 1] - route.xs[i];
    final dy = route.ys[i + 1] - route.ys[i];
    final x = route.xs[i] + dx * k;
    final y = route.ys[i] + dy * k;
    var heading = math.atan2(dx, dy) * 180 / math.pi;
    if (!outbound) heading += 180;

    const centre = SyntheticBusFleet._centre;
    const metres = SyntheticBusFleet._metresPerDegree;
    return BusMarker(
      id: id,
      label: route.label,
      position: LatLng(
        centre.latitude + y / metres,
        centre.longitude + x / (metres * cosLat),
      ),
      heading: heading % 360,
      variant: variant,
      endsEarly: endsEarly,
    );
  }
}
