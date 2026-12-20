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
import '../../features/live/live_vehicle_flag.dart' as _iw65cmk0;
import '../../features/network/route_direction.dart' as _ig4oj39u;

/// One bus on the live map, kept compact (about 100 bytes on the wire).
abstract class LiveVehicle
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LiveVehicle._({
    required this.plate,
    required this.lineId,
    this.direction,
    required this.lat,
    required this.lon,
    this.s,
    this.v,
    this.heading,
    required this.recordedAt,
    required this.flags,
    this.destination,
    this.endsAt,
    this.stuckSince,
  });

  factory LiveVehicle({
    required String plate,
    required String lineId,
    _ig4oj39u.RouteDirection? direction,
    required double lat,
    required double lon,
    double? s,
    double? v,
    double? heading,
    required DateTime recordedAt,
    required List<_iw65cmk0.LiveVehicleFlag> flags,
    String? destination,
    String? endsAt,
    DateTime? stuckSince,
  }) = _LiveVehicleImpl;

  factory LiveVehicle.fromJson(Map<String, dynamic> jsonSerialization) {
    return LiveVehicle(
      plate: jsonSerialization['plate'] as String,
      lineId: jsonSerialization['lineId'] as String,
      direction: jsonSerialization['direction'] == null
          ? null
          : _ig4oj39u.RouteDirection.fromJson(
              (jsonSerialization['direction'] as String),
            ),
      lat: (jsonSerialization['lat'] as num).toDouble(),
      lon: (jsonSerialization['lon'] as num).toDouble(),
      s: (jsonSerialization['s'] as num?)?.toDouble(),
      v: (jsonSerialization['v'] as num?)?.toDouble(),
      heading: (jsonSerialization['heading'] as num?)?.toDouble(),
      recordedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['recordedAt'],
      ),
      flags: _i00kdk3x.Protocol().deserialize<List<_iw65cmk0.LiveVehicleFlag>>(
        jsonSerialization['flags'],
      ),
      destination: jsonSerialization['destination'] as String?,
      endsAt: jsonSerialization['endsAt'] as String?,
      stuckSince: jsonSerialization['stuckSince'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(
              jsonSerialization['stuckSince'],
            ),
    );
  }

  /// The registration plate, e.g. `LTZ1521`. TfL's `vehicleId` is the same.
  String plate;

  /// The network line id, e.g. `73` or `n73`, as in `BusLine.lineId`.
  String lineId;

  /// The matched direction, or the feed's direction when the line has no
  /// stored shape. Null when neither is known.
  _ig4oj39u.RouteDirection? direction;

  /// The point on the route line at [s] while on route, otherwise the
  /// reported position.
  double lat;

  double lon;

  /// Estimated metres along the direction's route shape at [recordedAt].
  /// Null when the line has no stored shape.
  double? s;

  /// Estimated speed along the route in metres per second at [recordedAt].
  double? v;

  /// Degrees clockwise from north: the route line's heading at [s], or the
  /// reported bearing when the line has no stored shape.
  double? heading;

  /// When the latest fix was taken. Animate and count "updated N s ago"
  /// from this, not from when it arrived.
  DateTime recordedAt;

  List<_iw65cmk0.LiveVehicleFlag> flags;

  /// The destination shown on the bus, sometimes truncated by the feed.
  String? destination;

  /// The name of the stop where the trip ends, when it ends early: set
  /// exactly when [flags] holds `endsEarly`.
  String? endsAt;

  /// When the first fix of the still run was taken: set exactly when
  /// [flags] holds `stuck`.
  DateTime? stuckSince;

  /// Returns a shallow copy of this [LiveVehicle]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LiveVehicle copyWith({
    String? plate,
    String? lineId,
    _ig4oj39u.RouteDirection? direction,
    double? lat,
    double? lon,
    double? s,
    double? v,
    double? heading,
    DateTime? recordedAt,
    List<_iw65cmk0.LiveVehicleFlag>? flags,
    String? destination,
    String? endsAt,
    DateTime? stuckSince = const _isc.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LiveVehicle',
      'plate': plate,
      'lineId': lineId,
      if (direction != null) 'direction': direction?.toJson(),
      'lat': lat,
      'lon': lon,
      if (s != null) 's': s,
      if (v != null) 'v': v,
      if (heading != null) 'heading': heading,
      'recordedAt': recordedAt.toJson(),
      'flags': flags.toJson(valueToJson: (v) => v.toJson()),
      if (destination != null) 'destination': destination,
      if (endsAt != null) 'endsAt': endsAt,
      if (stuckSince != null) 'stuckSince': stuckSince?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LiveVehicle',
      'plate': plate,
      'lineId': lineId,
      if (direction != null) 'direction': direction?.toJson(),
      'lat': lat,
      'lon': lon,
      if (s != null) 's': s,
      if (v != null) 'v': v,
      if (heading != null) 'heading': heading,
      'recordedAt': recordedAt.toJson(),
      'flags': flags.toJson(valueToJson: (v) => v.toJson()),
      if (destination != null) 'destination': destination,
      if (endsAt != null) 'endsAt': endsAt,
      if (stuckSince != null) 'stuckSince': stuckSince?.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LiveVehicleImpl extends LiveVehicle {
  _LiveVehicleImpl({
    required String plate,
    required String lineId,
    _ig4oj39u.RouteDirection? direction,
    required double lat,
    required double lon,
    double? s,
    double? v,
    double? heading,
    required DateTime recordedAt,
    required List<_iw65cmk0.LiveVehicleFlag> flags,
    String? destination,
    String? endsAt,
    DateTime? stuckSince,
  }) : super._(
         plate: plate,
         lineId: lineId,
         direction: direction,
         lat: lat,
         lon: lon,
         s: s,
         v: v,
         heading: heading,
         recordedAt: recordedAt,
         flags: flags,
         destination: destination,
         endsAt: endsAt,
         stuckSince: stuckSince,
       );

  /// Returns a shallow copy of this [LiveVehicle]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LiveVehicle copyWith({
    String? plate,
    String? lineId,
    Object? direction = _Undefined,
    double? lat,
    double? lon,
    Object? s = _Undefined,
    Object? v = _Undefined,
    Object? heading = _Undefined,
    DateTime? recordedAt,
    List<_iw65cmk0.LiveVehicleFlag>? flags,
    Object? destination = _Undefined,
    Object? endsAt = _Undefined,
    DateTime? stuckSince = const _isc.$UndefinedDateTime(),
  }) {
    return LiveVehicle(
      plate: plate ?? this.plate,
      lineId: lineId ?? this.lineId,
      direction: direction is _ig4oj39u.RouteDirection?
          ? direction
          : this.direction,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      s: s is double? ? s : this.s,
      v: v is double? ? v : this.v,
      heading: heading is double? ? heading : this.heading,
      recordedAt: recordedAt ?? this.recordedAt,
      flags: flags ?? this.flags.map((e0) => e0).toList(),
      destination: destination is String? ? destination : this.destination,
      endsAt: endsAt is String? ? endsAt : this.endsAt,
      stuckSince: stuckSince is _isc.UndefinedSentinel
          ? this.stuckSince
          : stuckSince,
    );
  }
}
