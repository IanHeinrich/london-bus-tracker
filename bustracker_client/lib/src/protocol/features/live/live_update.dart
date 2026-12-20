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

/// One message on the live stream.
///
/// A snapshot replaces the app's whole set of buses; a delta changes it.
abstract class LiveUpdate
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LiveUpdate._({
    required this.serverTime,
    required this.isSnapshot,
    required this.vehicles,
    required this.removed,
    required this.truncated,
  });

  factory LiveUpdate({
    required DateTime serverTime,
    required bool isSnapshot,
    required List<_ixo30kpa.LiveVehicle> vehicles,
    required List<String> removed,
    required bool truncated,
  }) = _LiveUpdateImpl;

  factory LiveUpdate.fromJson(Map<String, dynamic> jsonSerialization) {
    return LiveUpdate(
      serverTime: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      isSnapshot: _isc.BoolJsonExtension.fromJson(
        jsonSerialization['isSnapshot'],
      ),
      vehicles: _i00kdk3x.Protocol().deserialize<List<_ixo30kpa.LiveVehicle>>(
        jsonSerialization['vehicles'],
      ),
      removed: _i00kdk3x.Protocol().deserialize<List<String>>(
        jsonSerialization['removed'],
      ),
      truncated: _isc.BoolJsonExtension.fromJson(
        jsonSerialization['truncated'],
      ),
    );
  }

  /// The server's clock in UTC, so the app can correct its own skew before
  /// animating from each vehicle's `recordedAt`.
  DateTime serverTime;

  /// True for the first message and the first after each subscription
  /// change: [vehicles] is then the whole set and [removed] is empty.
  bool isSnapshot;

  /// In a snapshot, every bus in the subscription. In a delta, the buses
  /// added or whose fix, flags, direction or line changed since the last
  /// message.
  List<_ixo30kpa.LiveVehicle> vehicles;

  /// Plates of buses that left the subscription or were forgotten.
  List<String> removed;

  /// True when the viewport held more buses than the cap and the farthest
  /// from its centre were left out.
  bool truncated;

  /// Returns a shallow copy of this [LiveUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LiveUpdate copyWith({
    DateTime? serverTime,
    bool? isSnapshot,
    List<_ixo30kpa.LiveVehicle>? vehicles,
    List<String>? removed,
    bool? truncated,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LiveUpdate',
      'serverTime': serverTime.toJson(),
      'isSnapshot': isSnapshot,
      'vehicles': vehicles.toJson(valueToJson: (v) => v.toJson()),
      'removed': removed.toJson(),
      'truncated': truncated,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LiveUpdate',
      'serverTime': serverTime.toJson(),
      'isSnapshot': isSnapshot,
      'vehicles': vehicles.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'removed': removed.toJson(),
      'truncated': truncated,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _LiveUpdateImpl extends LiveUpdate {
  _LiveUpdateImpl({
    required DateTime serverTime,
    required bool isSnapshot,
    required List<_ixo30kpa.LiveVehicle> vehicles,
    required List<String> removed,
    required bool truncated,
  }) : super._(
         serverTime: serverTime,
         isSnapshot: isSnapshot,
         vehicles: vehicles,
         removed: removed,
         truncated: truncated,
       );

  /// Returns a shallow copy of this [LiveUpdate]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LiveUpdate copyWith({
    DateTime? serverTime,
    bool? isSnapshot,
    List<_ixo30kpa.LiveVehicle>? vehicles,
    List<String>? removed,
    bool? truncated,
  }) {
    return LiveUpdate(
      serverTime: serverTime ?? this.serverTime,
      isSnapshot: isSnapshot ?? this.isSnapshot,
      vehicles: vehicles ?? this.vehicles.map((e0) => e0.copyWith()).toList(),
      removed: removed ?? this.removed.map((e0) => e0).toList(),
      truncated: truncated ?? this.truncated,
    );
  }
}
