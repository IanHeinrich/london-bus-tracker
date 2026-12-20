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

/// What the server reports about itself. Deliberately carries no feed data
/// and nothing about the caller: it exists so the app can tell "server
/// unreachable" from "server broken".
abstract class ServerStatus
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  ServerStatus._({
    required this.serverTime,
    required this.runMode,
    required this.version,
  });

  factory ServerStatus({
    required DateTime serverTime,
    required String runMode,
    required String version,
  }) = _ServerStatusImpl;

  factory ServerStatus.fromJson(Map<String, dynamic> jsonSerialization) {
    return ServerStatus(
      serverTime: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      runMode: jsonSerialization['runMode'] as String,
      version: jsonSerialization['version'] as String,
    );
  }

  /// The server's own clock in UTC, so a client can spot a large skew.
  DateTime serverTime;

  /// The run mode the server was started in: development, test, staging or
  /// production.
  String runMode;

  /// The server build's version: the release tag, or `dev` outside a
  /// release image.
  String version;

  /// Returns a shallow copy of this [ServerStatus]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  ServerStatus copyWith({
    DateTime? serverTime,
    String? runMode,
    String? version,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'ServerStatus',
      'serverTime': serverTime.toJson(),
      'runMode': runMode,
      'version': version,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'ServerStatus',
      'serverTime': serverTime.toJson(),
      'runMode': runMode,
      'version': version,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _ServerStatusImpl extends ServerStatus {
  _ServerStatusImpl({
    required DateTime serverTime,
    required String runMode,
    required String version,
  }) : super._(
         serverTime: serverTime,
         runMode: runMode,
         version: version,
       );

  /// Returns a shallow copy of this [ServerStatus]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  ServerStatus copyWith({
    DateTime? serverTime,
    String? runMode,
    String? version,
  }) {
    return ServerStatus(
      serverTime: serverTime ?? this.serverTime,
      runMode: runMode ?? this.runMode,
      version: version ?? this.version,
    );
  }
}
