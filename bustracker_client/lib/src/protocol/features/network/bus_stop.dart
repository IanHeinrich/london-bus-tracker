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

/// One bus stop, shared by every line that calls at it.
abstract class BusStop
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  BusStop._({
    this.id,
    required this.naptanId,
    required this.name,
    this.stopLetter,
    this.towards,
    required this.lat,
    required this.lon,
    required this.updatedAt,
  });

  factory BusStop({
    int? id,
    required String naptanId,
    required String name,
    String? stopLetter,
    String? towards,
    required double lat,
    required double lon,
    required DateTime updatedAt,
  }) = _BusStopImpl;

  factory BusStop.fromJson(Map<String, dynamic> jsonSerialization) {
    return BusStop(
      id: jsonSerialization['id'] as int?,
      naptanId: jsonSerialization['naptanId'] as String,
      name: jsonSerialization['name'] as String,
      stopLetter: jsonSerialization['stopLetter'] as String?,
      towards: jsonSerialization['towards'] as String?,
      lat: (jsonSerialization['lat'] as num).toDouble(),
      lon: (jsonSerialization['lon'] as num).toDouble(),
      updatedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  /// The database id, set if the object has been inserted into the
  /// database or if it has been fetched from the database. Otherwise,
  /// the id will be null.
  int? id;

  /// The NaPTAN ATCO code, e.g. `490000235V`. Matches BODS `DestinationRef`.
  String naptanId;

  String name;

  /// The letter on the stop flag, e.g. `V`, when it has one.
  String? stopLetter;

  /// TfL's "towards" text for the flag, when it has one.
  String? towards;

  double lat;

  double lon;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  /// Returns a shallow copy of this [BusStop]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  BusStop copyWith({
    int? id,
    String? naptanId,
    String? name,
    String? stopLetter,
    String? towards,
    double? lat,
    double? lon,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BusStop',
      if (id != null) 'id': id,
      'naptanId': naptanId,
      'name': name,
      if (stopLetter != null) 'stopLetter': stopLetter,
      if (towards != null) 'towards': towards,
      'lat': lat,
      'lon': lon,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BusStop',
      if (id != null) 'id': id,
      'naptanId': naptanId,
      'name': name,
      if (stopLetter != null) 'stopLetter': stopLetter,
      if (towards != null) 'towards': towards,
      'lat': lat,
      'lon': lon,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _BusStopImpl extends BusStop {
  _BusStopImpl({
    int? id,
    required String naptanId,
    required String name,
    String? stopLetter,
    String? towards,
    required double lat,
    required double lon,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         naptanId: naptanId,
         name: name,
         stopLetter: stopLetter,
         towards: towards,
         lat: lat,
         lon: lon,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [BusStop]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  BusStop copyWith({
    Object? id = _Undefined,
    String? naptanId,
    String? name,
    Object? stopLetter = _Undefined,
    Object? towards = _Undefined,
    double? lat,
    double? lon,
    DateTime? updatedAt,
  }) {
    return BusStop(
      id: id is int? ? id : this.id,
      naptanId: naptanId ?? this.naptanId,
      name: name ?? this.name,
      stopLetter: stopLetter is String? ? stopLetter : this.stopLetter,
      towards: towards is String? ? towards : this.towards,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
