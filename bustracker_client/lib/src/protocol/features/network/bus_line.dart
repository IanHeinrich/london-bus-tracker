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

/// One bus line, as the nightly network refresh last saw it listed.
abstract class BusLine
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  BusLine._({
    this.id,
    required this.lineId,
    required this.name,
    required this.updatedAt,
  });

  factory BusLine({
    int? id,
    required String lineId,
    required String name,
    required DateTime updatedAt,
  }) = _BusLineImpl;

  factory BusLine.fromJson(Map<String, dynamic> jsonSerialization) {
    return BusLine(
      id: jsonSerialization['id'] as int?,
      lineId: jsonSerialization['lineId'] as String,
      name: jsonSerialization['name'] as String,
      updatedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  /// The database id, set if the object has been inserted into the
  /// database or if it has been fetched from the database. Otherwise,
  /// the id will be null.
  int? id;

  /// The feed's line id, e.g. `73` or `n73`. Lowercase for night routes.
  String lineId;

  /// The public route name, e.g. `73` or `N73`.
  String name;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  /// Returns a shallow copy of this [BusLine]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  BusLine copyWith({
    int? id,
    String? lineId,
    String? name,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BusLine',
      if (id != null) 'id': id,
      'lineId': lineId,
      'name': name,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BusLine',
      if (id != null) 'id': id,
      'lineId': lineId,
      'name': name,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _BusLineImpl extends BusLine {
  _BusLineImpl({
    int? id,
    required String lineId,
    required String name,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         lineId: lineId,
         name: name,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [BusLine]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  BusLine copyWith({
    Object? id = _Undefined,
    String? lineId,
    String? name,
    DateTime? updatedAt,
  }) {
    return BusLine(
      id: id is int? ? id : this.id,
      lineId: lineId ?? this.lineId,
      name: name ?? this.name,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
