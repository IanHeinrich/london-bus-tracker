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
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// The drawn line and ordered stops of one line in one direction.
///
/// For a branching route this holds the longest branch only.
abstract class RouteShape
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  RouteShape._({
    this.id,
    required this.lineId,
    required this.direction,
    required this.points,
    required this.stopNaptanIds,
    required this.version,
    required this.updatedAt,
  });

  factory RouteShape({
    int? id,
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required List<double> points,
    required List<String> stopNaptanIds,
    required String version,
    required DateTime updatedAt,
  }) = _RouteShapeImpl;

  factory RouteShape.fromJson(Map<String, dynamic> jsonSerialization) {
    return RouteShape(
      id: jsonSerialization['id'] as int?,
      lineId: jsonSerialization['lineId'] as String,
      direction: _ig4oj39u.RouteDirection.fromJson(
        (jsonSerialization['direction'] as String),
      ),
      points: _i00kdk3x.Protocol().deserialize<List<double>>(
        jsonSerialization['points'],
      ),
      stopNaptanIds: _i00kdk3x.Protocol().deserialize<List<String>>(
        jsonSerialization['stopNaptanIds'],
      ),
      version: jsonSerialization['version'] as String,
      updatedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  /// The database id, set if the object has been inserted into the
  /// database or if it has been fetched from the database. Otherwise,
  /// the id will be null.
  int? id;

  String lineId;

  _ig4oj39u.RouteDirection direction;

  /// The polyline flattened as [lat, lon, lat, lon, ...], in travel order.
  List<double> points;

  /// NaPTAN ids of the stops in calling order.
  List<String> stopNaptanIds;

  /// A hash of [points] and [stopNaptanIds]. The app caches a shape by it
  /// and sends it back as `knownVersion`.
  String version;

  /// When the shape last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  /// Returns a shallow copy of this [RouteShape]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  RouteShape copyWith({
    int? id,
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    List<double>? points,
    List<String>? stopNaptanIds,
    String? version,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RouteShape',
      if (id != null) 'id': id,
      'lineId': lineId,
      'direction': direction.toJson(),
      'points': points.toJson(),
      'stopNaptanIds': stopNaptanIds.toJson(),
      'version': version,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RouteShape',
      if (id != null) 'id': id,
      'lineId': lineId,
      'direction': direction.toJson(),
      'points': points.toJson(),
      'stopNaptanIds': stopNaptanIds.toJson(),
      'version': version,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _RouteShapeImpl extends RouteShape {
  _RouteShapeImpl({
    int? id,
    required String lineId,
    required _ig4oj39u.RouteDirection direction,
    required List<double> points,
    required List<String> stopNaptanIds,
    required String version,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         lineId: lineId,
         direction: direction,
         points: points,
         stopNaptanIds: stopNaptanIds,
         version: version,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [RouteShape]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  RouteShape copyWith({
    Object? id = _Undefined,
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    List<double>? points,
    List<String>? stopNaptanIds,
    String? version,
    DateTime? updatedAt,
  }) {
    return RouteShape(
      id: id is int? ? id : this.id,
      lineId: lineId ?? this.lineId,
      direction: direction ?? this.direction,
      points: points ?? this.points.map((e0) => e0).toList(),
      stopNaptanIds:
          stopNaptanIds ?? this.stopNaptanIds.map((e0) => e0).toList(),
      version: version ?? this.version,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
