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
import 'package:bustracker_server/src/generated/protocol.dart' as _ixvr0t0u;
import 'package:serverpod/serverpod.dart' as _is;
import '../../features/cameras/route_camera.dart' as _isgrhr1b;

/// The available traffic cameras beside one line's route in one direction.
abstract class RouteCameras
    implements _is.SerializableModel, _is.ProtocolSerialization {
  RouteCameras._({
    required this.routeVersion,
    required this.cameraVersion,
    required this.cameras,
  });

  factory RouteCameras({
    required String routeVersion,
    required String cameraVersion,
    required List<_isgrhr1b.RouteCamera> cameras,
  }) = _RouteCamerasImpl;

  factory RouteCameras.fromJson(Map<String, dynamic> jsonSerialization) {
    return RouteCameras(
      routeVersion: jsonSerialization['routeVersion'] as String,
      cameraVersion: jsonSerialization['cameraVersion'] as String,
      cameras: _ixvr0t0u.Protocol().deserialize<List<_isgrhr1b.RouteCamera>>(
        jsonSerialization['cameras'],
      ),
    );
  }

  /// The version of the route shape [cameras] are measured along, as in
  /// `RouteShape.version`.
  String routeVersion;

  /// The version of the camera list they were matched from, as in
  /// `CameraList.version`.
  String cameraVersion;

  /// In order along the route. A camera the route passes twice, as on a
  /// loop, is listed at each pass.
  List<_isgrhr1b.RouteCamera> cameras;

  /// Returns a shallow copy of this [RouteCameras]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  RouteCameras copyWith({
    String? routeVersion,
    String? cameraVersion,
    List<_isgrhr1b.RouteCamera>? cameras,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'RouteCameras',
      'routeVersion': routeVersion,
      'cameraVersion': cameraVersion,
      'cameras': cameras.toJson(valueToJson: (v) => v.toJson()),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'RouteCameras',
      'routeVersion': routeVersion,
      'cameraVersion': cameraVersion,
      'cameras': cameras.toJson(valueToJson: (v) => v.toJsonForProtocol()),
    };
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _RouteCamerasImpl extends RouteCameras {
  _RouteCamerasImpl({
    required String routeVersion,
    required String cameraVersion,
    required List<_isgrhr1b.RouteCamera> cameras,
  }) : super._(
         routeVersion: routeVersion,
         cameraVersion: cameraVersion,
         cameras: cameras,
       );

  /// Returns a shallow copy of this [RouteCameras]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  RouteCameras copyWith({
    String? routeVersion,
    String? cameraVersion,
    List<_isgrhr1b.RouteCamera>? cameras,
  }) {
    return RouteCameras(
      routeVersion: routeVersion ?? this.routeVersion,
      cameraVersion: cameraVersion ?? this.cameraVersion,
      cameras: cameras ?? this.cameras.map((e0) => e0.copyWith()).toList(),
    );
  }
}
