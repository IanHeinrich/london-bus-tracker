import 'dart:math' as math;

import 'package:bustracker_server/src/generated/protocol.dart';

/// Checks a map box an endpoint was given.
///
/// Throws [InvalidBoundsException] for a box that is not finite numbers, is
/// out of range or is inverted, or is larger than [maxLatSpan] by
/// [maxLonSpan] degrees.
void checkBounds(
  double minLat,
  double minLon,
  double maxLat,
  double maxLon, {
  double maxLatSpan = double.infinity,
  double maxLonSpan = double.infinity,
}) {
  if (![minLat, minLon, maxLat, maxLon].every((v) => v.isFinite)) {
    throw InvalidBoundsException(message: 'Bounds must be finite numbers.');
  }
  if (minLat < -90 || maxLat > 90 || minLon < -180 || maxLon > 180) {
    throw InvalidBoundsException(message: 'Bounds are out of range.');
  }
  if (minLat > maxLat || minLon > maxLon) {
    throw InvalidBoundsException(message: 'Bounds are inverted.');
  }
  if (maxLat - minLat > maxLatSpan || maxLon - minLon > maxLonSpan) {
    throw InvalidBoundsException(message: 'Bounds are too large.');
  }
}

/// [items] nearest ([lat], [lon]) first, ties broken by [idOf].
///
/// Distances are on a flat projection around the point, which orders
/// correctly at a city's scale. Each is worked out once, not once per
/// comparison.
List<T> nearestFirst<T>(
  Iterable<T> items,
  double lat,
  double lon, {
  required double Function(T item) latOf,
  required double Function(T item) lonOf,
  required String Function(T item) idOf,
}) {
  final lonScale = math.cos(lat * math.pi / 180);
  final measured = <(double, T)>[
    for (final item in items)
      (
        _squared(latOf(item) - lat) + _squared((lonOf(item) - lon) * lonScale),
        item,
      ),
  ];
  measured.sort((a, b) {
    final byDistance = a.$1.compareTo(b.$1);
    return byDistance != 0 ? byDistance : idOf(a.$2).compareTo(idOf(b.$2));
  });
  return [for (final (_, item) in measured) item];
}

double _squared(double x) => x * x;
