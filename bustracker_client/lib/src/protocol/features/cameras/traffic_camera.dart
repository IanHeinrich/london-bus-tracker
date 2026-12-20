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

/// One TfL traffic camera (JamCam), as the hourly refresh last listed it.
abstract class TrafficCamera
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  TrafficCamera._({
    this.id,
    required this.cameraId,
    required this.name,
    this.view,
    required this.lat,
    required this.lon,
    required this.available,
    required this.updatedAt,
  });

  factory TrafficCamera({
    int? id,
    required String cameraId,
    required String name,
    String? view,
    required double lat,
    required double lon,
    required bool available,
    required DateTime updatedAt,
  }) = _TrafficCameraImpl;

  factory TrafficCamera.fromJson(Map<String, dynamic> jsonSerialization) {
    return TrafficCamera(
      id: jsonSerialization['id'] as int?,
      cameraId: jsonSerialization['cameraId'] as String,
      name: jsonSerialization['name'] as String,
      view: jsonSerialization['view'] as String?,
      lat: (jsonSerialization['lat'] as num).toDouble(),
      lon: (jsonSerialization['lon'] as num).toDouble(),
      available: _isc.BoolJsonExtension.fromJson(
        jsonSerialization['available'],
      ),
      updatedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['updatedAt'],
      ),
    );
  }

  /// The database id, set if the object has been inserted into the
  /// database or if it has been fetched from the database. Otherwise,
  /// the id will be null.
  int? id;

  /// TfL's id without its `JamCams_` prefix, e.g. `00001.07450`.
  String cameraId;

  /// TfL's name for the camera, e.g. `A406 Billet Upass E`.
  String name;

  /// TfL's free text for which way the camera faces, e.g.
  /// `East Facing (Home)`, when it has any.
  String? view;

  double lat;

  double lon;

  /// Whether TfL lists the camera as working and its still is on the
  /// JamCam bucket. Only available cameras are served.
  bool available;

  /// When the row last changed. A refresh that finds nothing new leaves it.
  DateTime updatedAt;

  /// Returns a shallow copy of this [TrafficCamera]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  TrafficCamera copyWith({
    int? id,
    String? cameraId,
    String? name,
    String? view,
    double? lat,
    double? lon,
    bool? available,
    DateTime? updatedAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'TrafficCamera',
      if (id != null) 'id': id,
      'cameraId': cameraId,
      'name': name,
      if (view != null) 'view': view,
      'lat': lat,
      'lon': lon,
      'available': available,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'TrafficCamera',
      if (id != null) 'id': id,
      'cameraId': cameraId,
      'name': name,
      if (view != null) 'view': view,
      'lat': lat,
      'lon': lon,
      'available': available,
      'updatedAt': updatedAt.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _TrafficCameraImpl extends TrafficCamera {
  _TrafficCameraImpl({
    int? id,
    required String cameraId,
    required String name,
    String? view,
    required double lat,
    required double lon,
    required bool available,
    required DateTime updatedAt,
  }) : super._(
         id: id,
         cameraId: cameraId,
         name: name,
         view: view,
         lat: lat,
         lon: lon,
         available: available,
         updatedAt: updatedAt,
       );

  /// Returns a shallow copy of this [TrafficCamera]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  TrafficCamera copyWith({
    Object? id = _Undefined,
    String? cameraId,
    String? name,
    Object? view = _Undefined,
    double? lat,
    double? lon,
    bool? available,
    DateTime? updatedAt,
  }) {
    return TrafficCamera(
      id: id is int? ? id : this.id,
      cameraId: cameraId ?? this.cameraId,
      name: name ?? this.name,
      view: view is String? ? view : this.view,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      available: available ?? this.available,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
