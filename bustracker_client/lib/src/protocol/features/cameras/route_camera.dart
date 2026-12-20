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

/// One pass of a route beside a traffic camera.
abstract class RouteCamera
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  RouteCamera._({
    required this.cameraId,
    required this.s,
    required this.offsetMetres,
  });

  factory RouteCamera({
    required String cameraId,
    required double s,
    required double offsetMetres,
  }) = _RouteCameraImpl;

  factory RouteCamera.fromJson(Map<String, dynamic> jsonSerialization) {
    return RouteCamera(
      cameraId: jsonSerialization['cameraId'] as String,
      s: (jsonSerialization['s'] as num).toDouble(),
      offsetMetres: (jsonSerialization['offsetMetres'] as num).toDouble(),
    );
  }

  /// As in `TrafficCamera.cameraId`.
  String cameraId;

  /// Metres along the route shape of the point nearest the camera. The
  /// same measure as `LiveVehicle.s`.
  double s;

  /// How far the camera is from the route line there, in metres.
  double offsetMetres;

  /// Returns a shallow copy of this [RouteCamera]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  RouteCamera copyWith({
    String? cameraId,
    double? s,
    double? offsetMetres,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RouteCamera',
      'cameraId': cameraId,
      's': s,
      'offsetMetres': offsetMetres,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RouteCamera',
      'cameraId': cameraId,
      's': s,
      'offsetMetres': offsetMetres,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _RouteCameraImpl extends RouteCamera {
  _RouteCameraImpl({
    required String cameraId,
    required double s,
    required double offsetMetres,
  }) : super._(
         cameraId: cameraId,
         s: s,
         offsetMetres: offsetMetres,
       );

  /// Returns a shallow copy of this [RouteCamera]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  RouteCamera copyWith({
    String? cameraId,
    double? s,
    double? offsetMetres,
  }) {
    return RouteCamera(
      cameraId: cameraId ?? this.cameraId,
      s: s ?? this.s,
      offsetMetres: offsetMetres ?? this.offsetMetres,
    );
  }
}
