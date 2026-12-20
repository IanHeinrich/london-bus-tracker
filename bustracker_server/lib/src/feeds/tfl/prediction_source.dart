import 'network_source.dart';

/// One arrival prediction: a bus expected at a stop.
class Prediction {
  const Prediction({
    required this.vehicleId,
    required this.tripId,
    required this.naptanId,
    required this.lineId,
    required this.expectedArrival,
    required this.timeToStation,
    this.lineName,
    this.direction,
    this.destinationName,
    this.stationName,
    this.readAt,
  });

  /// The registration plate, e.g. `LTZ1521`. Equals BODS `VehicleRef`, so
  /// this is the join to live positions.
  final String vehicleId;

  /// The trip id. With [vehicleId] it identifies a row: at a turnaround a
  /// bus carries predictions for its current and next trip at once. Empty
  /// when the feed gives none.
  final String tripId;

  /// The NaPTAN id of the stop the prediction is for.
  final String naptanId;

  /// The network line id, e.g. `73` or `n73`.
  final String lineId;

  /// The public route name, e.g. `N73`, when given.
  final String? lineName;

  /// Which way along the route the trip runs, when given.
  final TravelDirection? direction;

  /// The trip's destination as TfL shows it, when given.
  final String? destinationName;

  /// The stop's name as TfL gives it, when given.
  final String? stationName;

  /// When the bus is expected at the stop, in UTC.
  final DateTime expectedArrival;

  /// How far away the arrival was when the prediction was made.
  final Duration timeToStation;

  /// When TfL last refreshed this prediction (`timing.read`), in UTC: its
  /// real age. Null when the feed gives none.
  final DateTime? readAt;

  @override
  String toString() =>
      'Prediction($vehicleId, $tripId, $lineId, $naptanId, $expectedArrival)';
}

/// The arrival predictions feed.
///
/// An interface so a feed change is a new adapter, and so tests hand over
/// predictions instead of reaching the network.
abstract interface class PredictionSource {
  /// Every bus predicted at the stop [naptanId].
  Future<List<Prediction>> atStop(String naptanId);

  /// Every stop the bus with plate [vehicleId] is predicted at.
  Future<List<Prediction>> forVehicle(String vehicleId);
}
