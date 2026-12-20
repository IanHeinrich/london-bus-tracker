import 'package:bustracker_core/bustracker_core.dart' show GeoPoint, RouteLine;
import 'package:bustracker_server/src/feeds/tfl/network_source.dart';

/// How close a stop must be to a polyline to count as on it.
const double stopFitMetres = 40;

/// The one branch of a [RouteSequence] kept as its stored shape, and what
/// the choice was made from.
class BranchChoice {
  const BranchChoice({
    required this.stops,
    required this.points,
    required this.missingStops,
    required this.stopsOnLine,
    required this.keptLine,
  });

  /// The branch's stops in calling order.
  final List<SequenceStop> stops;

  /// The polyline that fits [stops]; empty when the feed gave none.
  final List<GeoPoint> points;

  /// How many stops the branch lists that the feed gave no details for, and
  /// so are not in [stops].
  final int missingStops;

  /// How many of [stops] lie on each of the sequence's polylines; -1 for one
  /// with fewer than two distinct points.
  final List<int> stopsOnLine;

  /// The index of the polyline kept; -1 when the feed gave none.
  final int keptLine;

  /// Whether the feed had nothing for this direction.
  bool get isEmpty => stops.isEmpty && points.isEmpty;
}

/// Picks one whole branch of [sequence] and the polyline that fits it.
///
/// The branch is the longest ordered route (ties: `Regular` service, then
/// feed order); without ordered routes, the longest stop fragment. The
/// polyline is the one with the most of that branch's stops within
/// [stopFitMetres] (ties: feed order), so the stops and the line agree.
BranchChoice chooseBranch(RouteSequence sequence) {
  final details = {
    for (final fragment in sequence.stopSequences)
      for (final stop in fragment.stops) stop.naptanId: stop,
  };
  final ids = _longestBranch(sequence);
  final stops = [for (final id in ids) ?details[id]];
  final stopsOnLine = [
    for (final line in sequence.lineStrings) _stopsOnLine(line, stops),
  ];
  var keptLine = -1;
  for (var i = 0; i < stopsOnLine.length; i++) {
    if (keptLine < 0 || stopsOnLine[i] > stopsOnLine[keptLine]) keptLine = i;
  }
  return BranchChoice(
    stops: stops,
    points: keptLine < 0 ? const [] : sequence.lineStrings[keptLine],
    missingStops: ids.length - stops.length,
    stopsOnLine: stopsOnLine,
    keptLine: keptLine,
  );
}

/// The NaPTAN ids of the longest branch of [sequence], in calling order.
List<String> _longestBranch(RouteSequence sequence) {
  if (sequence.orderedRoutes.isEmpty) {
    return [
      for (final stop in _longest(sequence.stopSequences.map((s) => s.stops)))
        stop.naptanId,
    ];
  }
  var best = sequence.orderedRoutes.first;
  for (final route in sequence.orderedRoutes.skip(1)) {
    final longer = route.naptanIds.length > best.naptanIds.length;
    final tieWonByRegular =
        route.naptanIds.length == best.naptanIds.length &&
        route.serviceType == 'Regular' &&
        best.serviceType != 'Regular';
    if (longer || tieWonByRegular) best = route;
  }
  return best.naptanIds;
}

/// How many of [stops] lie within [stopFitMetres] of [line]; -1 for a line
/// with fewer than two distinct points.
int _stopsOnLine(List<GeoPoint> line, List<SequenceStop> stops) {
  final RouteLine route;
  try {
    route = RouteLine(line);
  } on ArgumentError {
    return -1;
  }
  return stops
      .where((s) => route.project(s.position).offsetMetres <= stopFitMetres)
      .length;
}

/// The longest of [candidates], or an empty list when there are none.
List<T> _longest<T>(Iterable<List<T>> candidates) {
  var best = <T>[];
  for (final c in candidates) {
    if (c.length > best.length) best = c;
  }
  return best;
}
