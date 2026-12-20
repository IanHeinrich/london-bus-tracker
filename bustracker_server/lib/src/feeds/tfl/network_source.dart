import 'package:bustracker_core/bustracker_core.dart' show GeoPoint;

/// Which way along a route a sequence runs. The names are TfL's path
/// segments in `/Line/{id}/Route/Sequence/{direction}`.
enum TravelDirection { outbound, inbound }

/// One bus line as the network feed lists it.
class NetworkLine {
  const NetworkLine({required this.id, required this.name});

  /// The feed's line id, e.g. `73` or `n73`. Lowercase for night routes.
  final String id;

  /// The public route name, e.g. `73` or `N73`.
  final String name;
}

/// A stop on a route, in the order the bus calls at it.
class SequenceStop {
  const SequenceStop({
    required this.naptanId,
    required this.name,
    required this.position,
    this.stopLetter,
    this.towards,
  });

  /// The NaPTAN ATCO code, e.g. `490000235V`. Matches BODS `DestinationRef`.
  final String naptanId;

  final String name;

  final GeoPoint position;

  /// The letter on the stop flag, e.g. `V`, when it has one.
  final String? stopLetter;

  /// TfL's "towards" text for the flag, when it has one.
  final String? towards;
}

/// One fragment of a route's branch graph, with full stop details.
///
/// A branching route is several fragments (a trunk, then each branch). A
/// fragment is not a whole journey; [OrderedRoute] is.
class StopSequence {
  const StopSequence({required this.stops});

  final List<SequenceStop> stops;
}

/// One whole journey along a route, end to end, as NaPTAN ids in calling
/// order. A branching route has one per branch.
class OrderedRoute {
  const OrderedRoute({
    required this.name,
    required this.naptanIds,
    this.serviceType,
  });

  final String name;

  final List<String> naptanIds;

  /// `Regular` or `Night`, when given.
  final String? serviceType;
}

/// Everything the feed says about one line in one direction.
///
/// Branches are kept as the feed gives them: the stop fragments, the whole
/// journeys, and several polylines. Choosing between them is the caller's
/// decision.
class RouteSequence {
  const RouteSequence({
    required this.lineId,
    required this.direction,
    required this.stopSequences,
    required this.lineStrings,
    this.orderedRoutes = const [],
  });

  final String lineId;

  final TravelDirection direction;

  final List<StopSequence> stopSequences;

  /// Each polyline as ordered points, already in lat/lon.
  final List<List<GeoPoint>> lineStrings;

  final List<OrderedRoute> orderedRoutes;
}

/// The static bus network: lines, and each line's stops and shape.
///
/// An interface so a feed change is a new adapter, and so tests replay
/// recorded responses instead of reaching the network.
abstract interface class NetworkSource {
  /// Every bus line currently listed.
  Future<List<NetworkLine>> busLines();

  /// The stops and shape of [lineId] travelling in [direction].
  Future<RouteSequence> routeSequence(
    String lineId,
    TravelDirection direction,
  );
}
