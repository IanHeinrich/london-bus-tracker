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
import '../../features/network/bus_stop.dart' as _iolu2bla;
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// The stops of one line in one direction, in calling order, placed along
/// its route shape.
abstract class RouteStops
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  RouteStops._({
    required this.lineId,
    required this.direction,
    required this.version,
    required this.stops,
    required this.stopS,
    required this.terminusName,
  });

  factory RouteStops({
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required String version,
    required List<_iolu2bla.BusStop> stops,
    required List<double?> stopS,
    required String terminusName,
  }) = _RouteStopsImpl;

  factory RouteStops.fromJson(Map<String, dynamic> jsonSerialization) {
    return RouteStops(
      lineId: jsonSerialization['lineId'] as String,
      direction: _ig4oj39u.RouteDirection.fromJson(
        (jsonSerialization['direction'] as String),
      ),
      version: jsonSerialization['version'] as String,
      stops: _i00kdk3x.Protocol().deserialize<List<_iolu2bla.BusStop>>(
        jsonSerialization['stops'],
      ),
      stopS: _i00kdk3x.Protocol().deserialize<List<double?>>(
        jsonSerialization['stopS'],
      ),
      terminusName: jsonSerialization['terminusName'] as String,
    );
  }

  String lineId;

  _ig4oj39u.RouteDirection direction;

  /// The version of the route shape [stopS] is measured along, as in
  /// `RouteShape.version`.
  String version;

  List<_iolu2bla.BusStop> stops;

  /// Each stop's metres along the route shape, matching [stops] one for
  /// one, never decreasing; null for a stop the shape does not pass. The
  /// same measure as `LiveVehicle.s`.
  List<double?> stopS;

  /// The name of the last stop.
  String terminusName;

  /// Returns a shallow copy of this [RouteStops]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  RouteStops copyWith({
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    String? version,
    List<_iolu2bla.BusStop>? stops,
    List<double?>? stopS,
    String? terminusName,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RouteStops',
      'lineId': lineId,
      'direction': direction.toJson(),
      'version': version,
      'stops': stops.toJson(valueToJson: (v) => v.toJson()),
      'stopS': stopS.toJson(),
      'terminusName': terminusName,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RouteStops',
      'lineId': lineId,
      'direction': direction.toJson(),
      'version': version,
      'stops': stops.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'stopS': stopS.toJson(),
      'terminusName': terminusName,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _RouteStopsImpl extends RouteStops {
  _RouteStopsImpl({
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required String version,
    required List<_iolu2bla.BusStop> stops,
    required List<double?> stopS,
    required String terminusName,
  }) : super._(
         lineId: lineId,
         direction: direction,
         version: version,
         stops: stops,
         stopS: stopS,
         terminusName: terminusName,
       );

  /// Returns a shallow copy of this [RouteStops]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  RouteStops copyWith({
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    String? version,
    List<_iolu2bla.BusStop>? stops,
    List<double?>? stopS,
    String? terminusName,
  }) {
    return RouteStops(
      lineId: lineId ?? this.lineId,
      direction: direction ?? this.direction,
      version: version ?? this.version,
      stops: stops ?? this.stops.map((e0) => e0.copyWith()).toList(),
      stopS: stopS ?? this.stopS.map((e0) => e0).toList(),
      terminusName: terminusName ?? this.terminusName,
    );
  }
}
