/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:bustracker_client/src/protocol/protocol.dart' as _i00kdk3x;
import 'package:serverpod_client/serverpod_client.dart' as _isc;
import '../../features/live/live_vehicle.dart' as _ixo30kpa;
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// One bus predicted at a stop.
abstract class StopArrival
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopArrival._({
    required this.lineId,
    required this.lineName,
    this.direction,
    required this.destination,
    required this.plate,
    required this.tripId,
    required this.expectedArrival,
    required this.earliest,
    required this.latest,
    this.vehicle,
    this.stopsAway,
    this.metresAway,
  });

  factory StopArrival({
    required String lineId,
    required String lineName,
    _ig4oj39u.RouteDirection? direction,
    required String destination,
    required String plate,
    required String tripId,
    required DateTime expectedArrival,
    required DateTime earliest,
    required DateTime latest,
    _ixo30kpa.LiveVehicle? vehicle,
    int? stopsAway,
    double? metresAway,
  }) = _StopArrivalImpl;

  factory StopArrival.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopArrival(
      lineId: jsonSerialization['lineId'] as String,
      lineName: jsonSerialization['lineName'] as String,
      direction: jsonSerialization['direction'] == null
          ? null
          : _ig4oj39u.RouteDirection.fromJson(
              (jsonSerialization['direction'] as String),
            ),
      destination: jsonSerialization['destination'] as String,
      plate: jsonSerialization['plate'] as String,
      tripId: jsonSerialization['tripId'] as String,
      expectedArrival: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['expectedArrival'],
      ),
      earliest: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['earliest'],
      ),
      latest: _isc.DateTimeJsonExtension.fromJson(jsonSerialization['latest']),
      vehicle: jsonSerialization['vehicle'] == null
          ? null
          : _i00kdk3x.Protocol().deserialize<_ixo30kpa.LiveVehicle>(
              jsonSerialization['vehicle'],
            ),
      stopsAway: jsonSerialization['stopsAway'] as int?,
      metresAway: (jsonSerialization['metresAway'] as num?)?.toDouble(),
    );
  }

  /// The network line id, e.g. `73` or `n73`, as in `BusLine.lineId`.
  String lineId;

  /// The public route name, e.g. `73` or `N73`.
  String lineName;

  /// Which way the trip runs, when the prediction says.
  _ig4oj39u.RouteDirection? direction;

  /// The trip's destination as TfL shows it.
  String destination;

  /// The registration plate, e.g. `LTZ1521`.
  String plate;

  /// TfL's trip id. With [plate] it identifies the row: at a turnaround one
  /// bus can be predicted at a stop for two trips.
  String tripId;

  /// TfL's own prediction.
  DateTime expectedArrival;

  /// The range the bus is likely to arrive in, skewed late and wider for
  /// an older prediction. [earliest] is never before the answer's
  /// `serverTime`.
  DateTime earliest;

  DateTime latest;

  /// The bus's live position, or null when the feed has no recent fix for
  /// this plate ("No live GPS").
  _ixo30kpa.LiveVehicle? vehicle;

  /// How many stops the bus has still to reach, this one included: 1 when
  /// this is its next stop, 0 when the bus is at it (within 30 m either
  /// side). Null without a live position on this line, or when the stop is
  /// not ahead of the bus on its matched route as stored.
  int? stopsAway;

  /// Metres along the route from the bus to this stop, 0 when the bus is
  /// at it. Null exactly when [stopsAway] is.
  double? metresAway;

  /// Returns a shallow copy of this [StopArrival]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopArrival copyWith({
    String? lineId,
    String? lineName,
    _ig4oj39u.RouteDirection? direction,
    String? destination,
    String? plate,
    String? tripId,
    DateTime? expectedArrival,
    DateTime? earliest,
    DateTime? latest,
    _ixo30kpa.LiveVehicle? vehicle = const _UndefinedStopArrival$vehicle(),
    int? stopsAway,
    double? metresAway,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopArrival',
      'lineId': lineId,
      'lineName': lineName,
      if (direction != null) 'direction': direction?.toJson(),
      'destination': destination,
      'plate': plate,
      'tripId': tripId,
      'expectedArrival': expectedArrival.toJson(),
      'earliest': earliest.toJson(),
      'latest': latest.toJson(),
      if (vehicle != null) 'vehicle': vehicle?.toJson(),
      if (stopsAway != null) 'stopsAway': stopsAway,
      if (metresAway != null) 'metresAway': metresAway,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopArrival',
      'lineId': lineId,
      'lineName': lineName,
      if (direction != null) 'direction': direction?.toJson(),
      'destination': destination,
      'plate': plate,
      'tripId': tripId,
      'expectedArrival': expectedArrival.toJson(),
      'earliest': earliest.toJson(),
      'latest': latest.toJson(),
      if (vehicle != null) 'vehicle': vehicle?.toJsonForProtocol(),
      if (stopsAway != null) 'stopsAway': stopsAway,
      if (metresAway != null) 'metresAway': metresAway,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedStopArrival$vehicle extends _isc.UndefinedSentinel
    implements _ixo30kpa.LiveVehicle {
  const _UndefinedStopArrival$vehicle();
}

class _StopArrivalImpl extends StopArrival {
  _StopArrivalImpl({
    required String lineId,
    required String lineName,
    _ig4oj39u.RouteDirection? direction,
    required String destination,
    required String plate,
    required String tripId,
    required DateTime expectedArrival,
    required DateTime earliest,
    required DateTime latest,
    _ixo30kpa.LiveVehicle? vehicle,
    int? stopsAway,
    double? metresAway,
  }) : super._(
         lineId: lineId,
         lineName: lineName,
         direction: direction,
         destination: destination,
         plate: plate,
         tripId: tripId,
         expectedArrival: expectedArrival,
         earliest: earliest,
         latest: latest,
         vehicle: vehicle,
         stopsAway: stopsAway,
         metresAway: metresAway,
       );

  /// Returns a shallow copy of this [StopArrival]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopArrival copyWith({
    String? lineId,
    String? lineName,
    Object? direction = _Undefined,
    String? destination,
    String? plate,
    String? tripId,
    DateTime? expectedArrival,
    DateTime? earliest,
    DateTime? latest,
    _ixo30kpa.LiveVehicle? vehicle = const _UndefinedStopArrival$vehicle(),
    Object? stopsAway = _Undefined,
    Object? metresAway = _Undefined,
  }) {
    return StopArrival(
      lineId: lineId ?? this.lineId,
      lineName: lineName ?? this.lineName,
      direction: direction is _ig4oj39u.RouteDirection?
          ? direction
          : this.direction,
      destination: destination ?? this.destination,
      plate: plate ?? this.plate,
      tripId: tripId ?? this.tripId,
      expectedArrival: expectedArrival ?? this.expectedArrival,
      earliest: earliest ?? this.earliest,
      latest: latest ?? this.latest,
      vehicle: vehicle is _isc.UndefinedSentinel
          ? this.vehicle?.copyWith()
          : vehicle,
      stopsAway: stopsAway is int? ? stopsAway : this.stopsAway,
      metresAway: metresAway is double? ? metresAway : this.metresAway,
    );
  }
}
