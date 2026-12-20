import 'package:bustracker_server/src/feeds/non_empty.dart';

import 'network_source.dart';
import 'prediction_source.dart';

/// The predictions in a `/StopPoint/{id}/Arrivals` or
/// `/Vehicle/{plate}/Arrivals` response.
///
/// A row missing its vehicle, stop, line or expected time, or with one that
/// cannot be read, is left out: one bad row says nothing about the rest.
///
/// Throws [FormatException] when the body is not a list of objects.
List<Prediction> parsePredictions(Object? json) {
  if (json is! List) throw const FormatException('arrivals is not a list');
  final predictions = <Prediction>[];
  for (final row in json) {
    if (row is! Map) throw const FormatException('arrival is not an object');
    final prediction = _prediction(row);
    if (prediction != null) predictions.add(prediction);
  }
  return predictions;
}

Prediction? _prediction(Map row) {
  final vehicleId = nonEmpty(row['vehicleId']);
  final naptanId = nonEmpty(row['naptanId']);
  final lineId = nonEmpty(row['lineId']);
  final expectedArrival = _time(row['expectedArrival']);
  if (vehicleId == null ||
      naptanId == null ||
      lineId == null ||
      expectedArrival == null) {
    return null;
  }
  final timeToStation = row['timeToStation'];
  final timing = row['timing'];
  return Prediction(
    vehicleId: vehicleId,
    tripId: nonEmpty(row['tripId']) ?? '',
    naptanId: naptanId,
    lineId: lineId.toLowerCase(),
    lineName: nonEmpty(row['lineName']),
    direction: switch (nonEmpty(row['direction'])?.toLowerCase()) {
      'outbound' => TravelDirection.outbound,
      'inbound' => TravelDirection.inbound,
      _ => null,
    },
    destinationName: nonEmpty(row['destinationName']),
    stationName: nonEmpty(row['stationName']),
    expectedArrival: expectedArrival,
    timeToStation: timeToStation is num && timeToStation.isFinite
        ? Duration(seconds: timeToStation.round())
        : Duration.zero,
    readAt: timing is Map ? _time(timing['read']) : null,
  );
}

/// A UTC time, or null for a missing or unreadable one, or the feed's
/// `0001-01-01` placeholder for "never".
DateTime? _time(Object? value) {
  if (value is! String) return null;
  final parsed = DateTime.tryParse(value);
  if (parsed == null || parsed.year < 2000) return null;
  return parsed.toUtc();
}
