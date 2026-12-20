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
import '../../features/arrivals/upcoming_call.dart' as _i6tvxck3;
import '../../features/live/live_vehicle.dart' as _ixo30kpa;

/// Where one bus is and the stops it is predicted at, for the bus card.
abstract class BusJourney
    implements _is.SerializableModel, _is.ProtocolSerialization {
  BusJourney._({
    required this.serverTime,
    required this.predictionsAt,
    this.vehicle,
    required this.calls,
    this.endsAt,
  });

  factory BusJourney({
    required DateTime serverTime,
    required DateTime predictionsAt,
    _ixo30kpa.LiveVehicle? vehicle,
    required List<_i6tvxck3.UpcomingCall> calls,
    String? endsAt,
  }) = _BusJourneyImpl;

  factory BusJourney.fromJson(Map<String, dynamic> jsonSerialization) {
    return BusJourney(
      serverTime: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      predictionsAt: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['predictionsAt'],
      ),
      vehicle: jsonSerialization['vehicle'] == null
          ? null
          : _ixvr0t0u.Protocol().deserialize<_ixo30kpa.LiveVehicle>(
              jsonSerialization['vehicle'],
            ),
      calls: _ixvr0t0u.Protocol().deserialize<List<_i6tvxck3.UpcomingCall>>(
        jsonSerialization['calls'],
      ),
      endsAt: jsonSerialization['endsAt'] as String?,
    );
  }

  /// The server's clock in UTC when the answer was built. Count the
  /// vehicle's GPS age as this less its `recordedAt`.
  DateTime serverTime;

  /// When the predictions were fetched from TfL. Well over 30 s before
  /// [serverTime] only when TfL could not be reached and the last answer
  /// was served instead.
  DateTime predictionsAt;

  /// The bus's live position, or null when the feed has no recent fix for
  /// this plate.
  _ixo30kpa.LiveVehicle? vehicle;

  /// The stops ahead on the bus's current trip, in calling order. Empty
  /// when TfL predicts the bus nowhere.
  List<_i6tvxck3.UpcomingCall> calls;

  /// The name of the stop where the trip ends, when it ends early: from
  /// the live feed (`LiveVehicle.endsAt`) or, failing that, from the trip's
  /// predictions stopping well short of the end of its route.
  String? endsAt;

  /// Returns a shallow copy of this [BusJourney]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  BusJourney copyWith({
    DateTime? serverTime,
    DateTime? predictionsAt,
    _ixo30kpa.LiveVehicle? vehicle = const _UndefinedBusJourney$vehicle(),
    List<_i6tvxck3.UpcomingCall>? calls,
    String? endsAt,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'BusJourney',
      'serverTime': serverTime.toJson(),
      'predictionsAt': predictionsAt.toJson(),
      if (vehicle != null) 'vehicle': vehicle?.toJson(),
      'calls': calls.toJson(valueToJson: (v) => v.toJson()),
      if (endsAt != null) 'endsAt': endsAt,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'BusJourney',
      'serverTime': serverTime.toJson(),
      'predictionsAt': predictionsAt.toJson(),
      if (vehicle != null) 'vehicle': vehicle?.toJsonForProtocol(),
      'calls': calls.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      if (endsAt != null) 'endsAt': endsAt,
    };
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _UndefinedBusJourney$vehicle extends _is.UndefinedSentinel
    implements _ixo30kpa.LiveVehicle {
  const _UndefinedBusJourney$vehicle();
}

class _BusJourneyImpl extends BusJourney {
  _BusJourneyImpl({
    required DateTime serverTime,
    required DateTime predictionsAt,
    _ixo30kpa.LiveVehicle? vehicle,
    required List<_i6tvxck3.UpcomingCall> calls,
    String? endsAt,
  }) : super._(
         serverTime: serverTime,
         predictionsAt: predictionsAt,
         vehicle: vehicle,
         calls: calls,
         endsAt: endsAt,
       );

  /// Returns a shallow copy of this [BusJourney]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  BusJourney copyWith({
    DateTime? serverTime,
    DateTime? predictionsAt,
    _ixo30kpa.LiveVehicle? vehicle = const _UndefinedBusJourney$vehicle(),
    List<_i6tvxck3.UpcomingCall>? calls,
    Object? endsAt = _Undefined,
  }) {
    return BusJourney(
      serverTime: serverTime ?? this.serverTime,
      predictionsAt: predictionsAt ?? this.predictionsAt,
      vehicle: vehicle is _is.UndefinedSentinel
          ? this.vehicle?.copyWith()
          : vehicle,
      calls: calls ?? this.calls.map((e0) => e0.copyWith()).toList(),
      endsAt: endsAt is String? ? endsAt : this.endsAt,
    );
  }
}
