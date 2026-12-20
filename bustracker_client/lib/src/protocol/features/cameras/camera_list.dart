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
import '../../features/cameras/traffic_camera.dart' as _inhiudpm;

/// Every available traffic camera, with a version the app caches them by.
abstract class CameraList
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  CameraList._({
    required this.version,
    required this.cameras,
    this.clipsBaseUrl,
  });

  factory CameraList({
    required String version,
    required List<_inhiudpm.TrafficCamera> cameras,
    String? clipsBaseUrl,
  }) = _CameraListImpl;

  factory CameraList.fromJson(Map<String, dynamic> jsonSerialization) {
    return CameraList(
      version: jsonSerialization['version'] as String,
      cameras: _i00kdk3x.Protocol().deserialize<List<_inhiudpm.TrafficCamera>>(
        jsonSerialization['cameras'],
      ),
      clipsBaseUrl: jsonSerialization['clipsBaseUrl'] as String?,
    );
  }

  /// A hash of the cameras served and [clipsBaseUrl]. The app sends it
  /// back as `knownVersion`; it stays the same while the list does, across
  /// restarts too.
  String version;

  /// Available cameras only, by camera id.
  List<_inhiudpm.TrafficCamera> cameras;

  /// Where to fetch clips from, as `<clipsBaseUrl>/cams/<cameraId>.mp4`
  /// (e.g. `https://media.londonbustracker.co.uk`); null when clips are off,
  /// and then the app does not offer them. Part of [version].
  String? clipsBaseUrl;

  /// Returns a shallow copy of this [CameraList]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  CameraList copyWith({
    String? version,
    List<_inhiudpm.TrafficCamera>? cameras,
    String? clipsBaseUrl,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'CameraList',
      'version': version,
      'cameras': cameras.toJson(valueToJson: (v) => v.toJson()),
      if (clipsBaseUrl != null) 'clipsBaseUrl': clipsBaseUrl,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'CameraList',
      'version': version,
      'cameras': cameras.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      if (clipsBaseUrl != null) 'clipsBaseUrl': clipsBaseUrl,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _CameraListImpl extends CameraList {
  _CameraListImpl({
    required String version,
    required List<_inhiudpm.TrafficCamera> cameras,
    String? clipsBaseUrl,
  }) : super._(
         version: version,
         cameras: cameras,
         clipsBaseUrl: clipsBaseUrl,
       );

  /// Returns a shallow copy of this [CameraList]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  CameraList copyWith({
    String? version,
    List<_inhiudpm.TrafficCamera>? cameras,
    Object? clipsBaseUrl = _Undefined,
  }) {
    return CameraList(
      version: version ?? this.version,
      cameras: cameras ?? this.cameras.map((e0) => e0.copyWith()).toList(),
      clipsBaseUrl: clipsBaseUrl is String? ? clipsBaseUrl : this.clipsBaseUrl,
    );
  }
}
