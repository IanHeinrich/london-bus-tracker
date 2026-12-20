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
import 'package:serverpod_client/serverpod_client.dart' as _isc;
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// One line calling at a stop, in one direction.
abstract class StopLine
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopLine._({
    required this.lineId,
    required this.name,
    required this.direction,
    required this.terminusName,
  });

  factory StopLine({
    required String lineId,
    required String name,
    required _ig4oj39u.RouteDirection direction,
    required String terminusName,
  }) = _StopLineImpl;

  factory StopLine.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopLine(
      lineId: jsonSerialization['lineId'] as String,
      name: jsonSerialization['name'] as String,
      direction: _ig4oj39u.RouteDirection.fromJson(
        (jsonSerialization['direction'] as String),
      ),
      terminusName: jsonSerialization['terminusName'] as String,
    );
  }

  /// The network line id, e.g. `73` or `n73`, as in `BusLine.lineId`.
  String lineId;

  /// The public route name, e.g. `73` or `N73`.
  String name;

  _ig4oj39u.RouteDirection direction;

  /// The name of the stop where the stored route ends in this direction.
  String terminusName;

  /// Returns a shallow copy of this [StopLine]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopLine copyWith({
    String? lineId,
    String? name,
    _ig4oj39u.RouteDirection? direction,
    String? terminusName,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopLine',
      'lineId': lineId,
      'name': name,
      'direction': direction.toJson(),
      'terminusName': terminusName,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopLine',
      'lineId': lineId,
      'name': name,
      'direction': direction.toJson(),
      'terminusName': terminusName,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _StopLineImpl extends StopLine {
  _StopLineImpl({
    required String lineId,
    required String name,
    required _ig4oj39u.RouteDirection direction,
    required String terminusName,
  }) : super._(
         lineId: lineId,
         name: name,
         direction: direction,
         terminusName: terminusName,
       );

  /// Returns a shallow copy of this [StopLine]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopLine copyWith({
    String? lineId,
    String? name,
    _ig4oj39u.RouteDirection? direction,
    String? terminusName,
  }) {
    return StopLine(
      lineId: lineId ?? this.lineId,
      name: name ?? this.name,
      direction: direction ?? this.direction,
      terminusName: terminusName ?? this.terminusName,
    );
  }
}
