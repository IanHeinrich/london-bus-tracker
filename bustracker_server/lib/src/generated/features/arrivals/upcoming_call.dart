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
import 'package:serverpod/serverpod.dart' as _is;

/// One stop a bus is predicted at.
abstract class UpcomingCall
    implements _is.SerializableModel, _is.ProtocolSerialization {
  UpcomingCall._({
    required this.naptanId,
    required this.stopName,
    required this.expectedArrival,
    required this.earliest,
    required this.latest,
  });

  factory UpcomingCall({
    required String naptanId,
    required String stopName,
    required DateTime expectedArrival,
    required DateTime earliest,
    required DateTime latest,
  }) = _UpcomingCallImpl;

  factory UpcomingCall.fromJson(Map<String, dynamic> jsonSerialization) {
    return UpcomingCall(
      naptanId: jsonSerialization['naptanId'] as String,
      stopName: jsonSerialization['stopName'] as String,
      expectedArrival: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['expectedArrival'],
      ),
      earliest: _is.DateTimeJsonExtension.fromJson(
        jsonSerialization['earliest'],
      ),
      latest: _is.DateTimeJsonExtension.fromJson(jsonSerialization['latest']),
    );
  }

  String naptanId;

  String stopName;

  /// TfL's own prediction.
  DateTime expectedArrival;

  /// The range the bus is likely to arrive in, as in `StopArrival`.
  /// [earliest] is never before the answer's `serverTime`.
  DateTime earliest;

  DateTime latest;

  /// Returns a shallow copy of this [UpcomingCall]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  UpcomingCall copyWith({
    String? naptanId,
    String? stopName,
    DateTime? expectedArrival,
    DateTime? earliest,
    DateTime? latest,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'UpcomingCall',
      'naptanId': naptanId,
      'stopName': stopName,
      'expectedArrival': expectedArrival.toJson(),
      'earliest': earliest.toJson(),
      'latest': latest.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'UpcomingCall',
      'naptanId': naptanId,
      'stopName': stopName,
      'expectedArrival': expectedArrival.toJson(),
      'earliest': earliest.toJson(),
      'latest': latest.toJson(),
    };
  }

  @override
  String toString() {
    return _is.SerializationManager.encode(this);
  }
}

class _UpcomingCallImpl extends UpcomingCall {
  _UpcomingCallImpl({
    required String naptanId,
    required String stopName,
    required DateTime expectedArrival,
    required DateTime earliest,
    required DateTime latest,
  }) : super._(
         naptanId: naptanId,
         stopName: stopName,
         expectedArrival: expectedArrival,
         earliest: earliest,
         latest: latest,
       );

  /// Returns a shallow copy of this [UpcomingCall]
  /// with some or all fields replaced by the given arguments.
  @_is.useResult
  @override
  UpcomingCall copyWith({
    String? naptanId,
    String? stopName,
    DateTime? expectedArrival,
    DateTime? earliest,
    DateTime? latest,
  }) {
    return UpcomingCall(
      naptanId: naptanId ?? this.naptanId,
      stopName: stopName ?? this.stopName,
      expectedArrival: expectedArrival ?? this.expectedArrival,
      earliest: earliest ?? this.earliest,
      latest: latest ?? this.latest,
    );
  }
}
