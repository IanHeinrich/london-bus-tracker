import 'package:bustracker_lab/src/util/json_values.dart';
import 'package:bustracker_lab/src/util/time.dart';

/// One TfL prediction from a `/Line/{ids}/Arrivals` response, the fields
/// the ETA backtest needs.
class TflArrivalRow {
  const TflArrivalRow({
    required this.vehicleId,
    required this.naptanId,
    required this.expectedArrival,
    this.lineId,
    this.direction,
    this.tripId,
    this.timeToStation,
    this.timestamp,
    this.readAt,
    this.destinationName,
  });

  /// `vehicleId`, the registration plate.
  final String vehicleId;

  /// `naptanId`, the stop.
  final String naptanId;

  /// `expectedArrival`, as TfL wrote it.
  final String expectedArrival;

  /// `lineId`, such as "73" or "n29".
  final String? lineId;

  /// `direction`, "inbound" or "outbound".
  final String? direction;

  final String? tripId;

  /// `timeToStation`, in seconds.
  final num? timeToStation;

  /// `timestamp`, when TfL's cache was filled.
  final String? timestamp;

  /// `timing.read`, the age of this prediction.
  final String? readAt;

  final String? destinationName;

  /// The key under which a repeat of this prediction is recognised: the
  /// same vehicle, trip, line and stop.
  String get dedupeKey => '$vehicleId|$tripId|$lineId|$naptanId';

  /// The row as one line of the capture's `arrivals-*.ndjson.gz` files,
  /// with the time we polled. Absent fields are left out.
  Map<String, Object> toJson({required DateTime polledAt}) => {
    'poll': isoUtc(polledAt),
    'vehicle': vehicleId,
    'naptan': naptanId,
    'line': ?lineId,
    'direction': ?direction,
    'trip': ?tripId,
    'expected': expectedArrival,
    'timeToStation': ?timeToStation,
    'timestamp': ?timestamp,
    'read': ?readAt,
    'destination': ?destinationName,
  };
}

/// The predictions in the decoded `/Line/{ids}/Arrivals` body [json], and
/// how many rows were left out for a missing vehicle, stop or expected time.
///
/// Throws [FormatException] when the body is not a list.
(List<TflArrivalRow>, int) parseArrivalRows(Object? json) {
  if (json is! List) throw const FormatException('arrivals is not a list');
  final rows = <TflArrivalRow>[];
  var skipped = 0;
  for (final row in json) {
    final parsed = row is Map ? _row(row) : null;
    if (parsed == null) {
      skipped++;
    } else {
      rows.add(parsed);
    }
  }
  return (rows, skipped);
}

TflArrivalRow? _row(Map<dynamic, dynamic> row) {
  final vehicleId = jsonText(row['vehicleId']);
  final naptanId = jsonText(row['naptanId']);
  final expected = jsonText(row['expectedArrival']);
  if (vehicleId == null || naptanId == null || expected == null) return null;
  final timeToStation = row['timeToStation'];
  final timing = row['timing'];
  return TflArrivalRow(
    vehicleId: vehicleId,
    naptanId: naptanId,
    expectedArrival: expected,
    lineId: jsonText(row['lineId']),
    direction: jsonText(row['direction']),
    tripId: jsonText(row['tripId']),
    timeToStation: timeToStation is num && timeToStation.isFinite
        ? timeToStation
        : null,
    timestamp: jsonText(row['timestamp']),
    readAt: timing is Map ? jsonText(timing['read']) : null,
    destinationName: jsonText(row['destinationName']),
  );
}
