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
import '../../features/arrivals/stop_arrival.dart' as _idjea9fb;

/// The buses predicted at one stop, soonest first, each joined to its live
/// position when the feed has one.
abstract class StopArrivals
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopArrivals._({
    required this.serverTime,
    required this.naptanId,
    required this.predictionsAt,
    required this.arrivals,
  });

  factory StopArrivals({
    required DateTime serverTime,
    required String naptanId,
    required DateTime predictionsAt,
    required List<_idjea9fb.StopArrival> arrivals,
  }) = _StopArrivalsImpl;

  factory StopArrivals.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopArrivals(
      serverTime: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      naptanId: jsonSerialization['naptanId'] as String,
      predictionsAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['predictionsAt'],
      ),
      arrivals: _i00kdk3x.Protocol().deserialize<List<_idjea9fb.StopArrival>>(
        jsonSerialization['arrivals'],
      ),
    );
  }

  /// The server's clock in UTC when the answer was built. Count a
  /// vehicle's GPS age as this less its `recordedAt`.
  DateTime serverTime;

  String naptanId;

  /// When the predictions were fetched from TfL. Well over 30 s before
  /// [serverTime] only when TfL could not be reached and the last answer
  /// was served instead.
  DateTime predictionsAt;

  /// In order of expected arrival.
  List<_idjea9fb.StopArrival> arrivals;

  /// Returns a shallow copy of this [StopArrivals]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopArrivals copyWith({
    DateTime? serverTime,
    String? naptanId,
    DateTime? predictionsAt,
    List<_idjea9fb.StopArrival>? arrivals,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopArrivals',
      'serverTime': serverTime.toJson(),
      'naptanId': naptanId,
      'predictionsAt': predictionsAt.toJson(),
      'arrivals': arrivals.toJson(valueToJson: (v) => v.toJson()),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopArrivals',
      'serverTime': serverTime.toJson(),
      'naptanId': naptanId,
      'predictionsAt': predictionsAt.toJson(),
      'arrivals': arrivals.toJson(valueToJson: (v) => v.toJsonForProtocol()),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _StopArrivalsImpl extends StopArrivals {
  _StopArrivalsImpl({
    required DateTime serverTime,
    required String naptanId,
    required DateTime predictionsAt,
    required List<_idjea9fb.StopArrival> arrivals,
  }) : super._(
         serverTime: serverTime,
         naptanId: naptanId,
         predictionsAt: predictionsAt,
         arrivals: arrivals,
       );

  /// Returns a shallow copy of this [StopArrivals]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopArrivals copyWith({
    DateTime? serverTime,
    String? naptanId,
    DateTime? predictionsAt,
    List<_idjea9fb.StopArrival>? arrivals,
  }) {
    return StopArrivals(
      serverTime: serverTime ?? this.serverTime,
      naptanId: naptanId ?? this.naptanId,
      predictionsAt: predictionsAt ?? this.predictionsAt,
      arrivals: arrivals ?? this.arrivals.map((e0) => e0.copyWith()).toList(),
    );
  }
}
