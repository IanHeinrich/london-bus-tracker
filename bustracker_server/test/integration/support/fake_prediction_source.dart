import 'dart:async';

import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/prediction_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';

/// A [PredictionSource] that answers with what a test hands it, with no
/// network. A stop or bus with nothing set is predicted nowhere, as TfL
/// answers an empty list.
class FakePredictionSource implements PredictionSource {
  /// Predictions per stop NaPTAN id.
  final Map<String, List<Prediction>> stops = {};

  /// Predictions per plate.
  final Map<String, List<Prediction>> vehicles = {};

  /// When set, every fetch throws it, as TfL failing would.
  Exception? failure;

  /// When set, every fetch waits for it before answering.
  Completer<void>? gate;

  /// Every fetch, as `stop:X` or `vehicle:P`, in order.
  final List<String> requested = [];

  int get fetches => requested.length;

  @override
  Future<List<Prediction>> atStop(String naptanId) =>
      _answer('stop:$naptanId', stops[naptanId]);

  @override
  Future<List<Prediction>> forVehicle(String vehicleId) =>
      _answer('vehicle:$vehicleId', vehicles[vehicleId]);

  Future<List<Prediction>> _answer(String key, List<Prediction>? set) async {
    requested.add(key);
    await gate?.future;
    final failing = failure;
    if (failing != null) throw failing;
    return List.of(set ?? const <Prediction>[]);
  }
}

/// A failure as [TflClient] reports TfL answering an error.
TflRequestException tflFailure() => TflRequestException(
  'HTTP 503',
  url: Uri.parse('https://api.tfl.gov.uk/StopPoint/x/Arrivals'),
  statusCode: 503,
);

/// A route 73 prediction for [plate] at [naptanId], expected [inTime] after
/// [now] and refreshed by TfL [age] before [now].
Prediction prediction(
  String plate,
  String naptanId, {
  required DateTime now,
  required Duration inTime,
  Duration age = Duration.zero,
  String tripId = '391656',
  String lineId = '73',
  TravelDirection direction = TravelDirection.outbound,
  String destination = 'Stoke Newington, Common',
}) => Prediction(
  vehicleId: plate,
  tripId: tripId,
  naptanId: naptanId,
  lineId: lineId,
  lineName: lineId.toUpperCase(),
  direction: direction,
  destinationName: destination,
  stationName: 'TfL name for $naptanId',
  expectedArrival: now.add(inTime),
  timeToStation: inTime + age,
  readAt: now.subtract(age),
);
