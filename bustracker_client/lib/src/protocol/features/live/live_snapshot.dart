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
import '../../features/live/live_vehicle.dart' as _ixo30kpa;

/// The live buses on one line, in order along each direction.
abstract class LiveSnapshot
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LiveSnapshot._({
    required this.serverTime,
    required this.vehicles,
    required this.truncated,
  });

  factory LiveSnapshot({
    required DateTime serverTime,
    required List<_ixo30kpa.LiveVehicle> vehicles,
    required bool truncated,
  }) = _LiveSnapshotImpl;

  factory LiveSnapshot.fromJson(Map<String, dynamic> jsonSerialization) {
    return LiveSnapshot(
      serverTime: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      vehicles: _i00kdk3x.Protocol().deserialize<List<_ixo30kpa.LiveVehicle>>(
        jsonSerialization['vehicles'],
      ),
      truncated: _isc.BoolJsonExtension.fromJson(
        jsonSerialization['truncated'],
      ),
    );
  }

  /// The server's clock in UTC, so the app can correct its own skew before
  /// animating from each vehicle's `recordedAt`.
  DateTime serverTime;

  List<_ixo30kpa.LiveVehicle> vehicles;

  /// True when the line had more buses than the cap and the last of them
  /// were left out.
  bool truncated;

  /// Returns a shallow copy of this [LiveSnapshot]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LiveSnapshot copyWith({
    DateTime? serverTime,
    List<_ixo30kpa.LiveVehicle>? vehicles,
    bool? truncated,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LiveSnapshot',
      'serverTime': serverTime.toJson(),
      'vehicles': vehicles.toJson(valueToJson: (v) => v.toJson()),
      'truncated': truncated,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LiveSnapshot',
      'serverTime': serverTime.toJson(),
      'vehicles': vehicles.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'truncated': truncated,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _LiveSnapshotImpl extends LiveSnapshot {
  _LiveSnapshotImpl({
    required DateTime serverTime,
    required List<_ixo30kpa.LiveVehicle> vehicles,
    required bool truncated,
  }) : super._(
         serverTime: serverTime,
         vehicles: vehicles,
         truncated: truncated,
       );

  /// Returns a shallow copy of this [LiveSnapshot]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LiveSnapshot copyWith({
    DateTime? serverTime,
    List<_ixo30kpa.LiveVehicle>? vehicles,
    bool? truncated,
  }) {
    return LiveSnapshot(
      serverTime: serverTime ?? this.serverTime,
      vehicles: vehicles ?? this.vehicles.map((e0) => e0.copyWith()).toList(),
      truncated: truncated ?? this.truncated,
    );
  }
}
