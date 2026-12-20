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
import '../../features/line_status/line_disruption.dart' as _ifgrhn44;

/// The disruptions in force now on the lines asked about.
abstract class LineStatuses
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LineStatuses._({
    required this.serverTime,
    required this.fetchedAt,
    required this.disruptions,
  });

  factory LineStatuses({
    required DateTime serverTime,
    required DateTime fetchedAt,
    required List<_ifgrhn44.LineDisruption> disruptions,
  }) = _LineStatusesImpl;

  factory LineStatuses.fromJson(Map<String, dynamic> jsonSerialization) {
    return LineStatuses(
      serverTime: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['serverTime'],
      ),
      fetchedAt: _isc.DateTimeJsonExtension.fromJson(
        jsonSerialization['fetchedAt'],
      ),
      disruptions: _i00kdk3x.Protocol()
          .deserialize<List<_ifgrhn44.LineDisruption>>(
            jsonSerialization['disruptions'],
          ),
    );
  }

  /// The server's clock when this was sent.
  DateTime serverTime;

  /// When the server last fetched the statuses from TfL.
  DateTime fetchedAt;

  /// One entry per status in force that is not "Good Service"; empty when
  /// every line asked about runs normally.
  List<_ifgrhn44.LineDisruption> disruptions;

  /// Returns a shallow copy of this [LineStatuses]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LineStatuses copyWith({
    DateTime? serverTime,
    DateTime? fetchedAt,
    List<_ifgrhn44.LineDisruption>? disruptions,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LineStatuses',
      'serverTime': serverTime.toJson(),
      'fetchedAt': fetchedAt.toJson(),
      'disruptions': disruptions.toJson(valueToJson: (v) => v.toJson()),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LineStatuses',
      'serverTime': serverTime.toJson(),
      'fetchedAt': fetchedAt.toJson(),
      'disruptions': disruptions.toJson(
        valueToJson: (v) => v.toJsonForProtocol(),
      ),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _LineStatusesImpl extends LineStatuses {
  _LineStatusesImpl({
    required DateTime serverTime,
    required DateTime fetchedAt,
    required List<_ifgrhn44.LineDisruption> disruptions,
  }) : super._(
         serverTime: serverTime,
         fetchedAt: fetchedAt,
         disruptions: disruptions,
       );

  /// Returns a shallow copy of this [LineStatuses]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LineStatuses copyWith({
    DateTime? serverTime,
    DateTime? fetchedAt,
    List<_ifgrhn44.LineDisruption>? disruptions,
  }) {
    return LineStatuses(
      serverTime: serverTime ?? this.serverTime,
      fetchedAt: fetchedAt ?? this.fetchedAt,
      disruptions:
          disruptions ?? this.disruptions.map((e0) => e0.copyWith()).toList(),
    );
  }
}
