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

/// A bus line's status from TfL that is in force now and is not
/// "Good Service", e.g. a diversion for works.
abstract class LineDisruption
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LineDisruption._({
    required this.lineId,
    required this.lineName,
    required this.severity,
    this.reason,
    required this.diverted,
    this.validFrom,
    this.validTo,
  });

  factory LineDisruption({
    required String lineId,
    required String lineName,
    required String severity,
    String? reason,
    required bool diverted,
    DateTime? validFrom,
    DateTime? validTo,
  }) = _LineDisruptionImpl;

  factory LineDisruption.fromJson(Map<String, dynamic> jsonSerialization) {
    return LineDisruption(
      lineId: jsonSerialization['lineId'] as String,
      lineName: jsonSerialization['lineName'] as String,
      severity: jsonSerialization['severity'] as String,
      reason: jsonSerialization['reason'] as String?,
      diverted: _isc.BoolJsonExtension.fromJson(jsonSerialization['diverted']),
      validFrom: jsonSerialization['validFrom'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['validFrom']),
      validTo: jsonSerialization['validTo'] == null
          ? null
          : _isc.DateTimeJsonExtension.fromJson(jsonSerialization['validTo']),
    );
  }

  /// The network line id, e.g. `73` or `n73`, as in `BusLine.lineId`.
  String lineId;

  /// The line's name as TfL shows it, e.g. `73` or `N73`.
  String lineName;

  /// TfL's severity text, e.g. `Special Service` or `Minor Delays`.
  String severity;

  /// TfL's explanation, trimmed to at most 1000 characters. Null when TfL
  /// gives none.
  String? reason;

  /// Whether the reason says the line is diverted.
  bool diverted;

  /// When the status began and ends, when TfL says.
  DateTime? validFrom;

  DateTime? validTo;

  /// Returns a shallow copy of this [LineDisruption]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LineDisruption copyWith({
    String? lineId,
    String? lineName,
    String? severity,
    String? reason,
    bool? diverted,
    DateTime? validFrom = const _isc.$UndefinedDateTime(),
    DateTime? validTo = const _isc.$UndefinedDateTime(),
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LineDisruption',
      'lineId': lineId,
      'lineName': lineName,
      'severity': severity,
      if (reason != null) 'reason': reason,
      'diverted': diverted,
      if (validFrom != null) 'validFrom': validFrom?.toJson(),
      if (validTo != null) 'validTo': validTo?.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LineDisruption',
      'lineId': lineId,
      'lineName': lineName,
      'severity': severity,
      if (reason != null) 'reason': reason,
      'diverted': diverted,
      if (validFrom != null) 'validFrom': validFrom?.toJson(),
      if (validTo != null) 'validTo': validTo?.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LineDisruptionImpl extends LineDisruption {
  _LineDisruptionImpl({
    required String lineId,
    required String lineName,
    required String severity,
    String? reason,
    required bool diverted,
    DateTime? validFrom,
    DateTime? validTo,
  }) : super._(
         lineId: lineId,
         lineName: lineName,
         severity: severity,
         reason: reason,
         diverted: diverted,
         validFrom: validFrom,
         validTo: validTo,
       );

  /// Returns a shallow copy of this [LineDisruption]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LineDisruption copyWith({
    String? lineId,
    String? lineName,
    String? severity,
    Object? reason = _Undefined,
    bool? diverted,
    DateTime? validFrom = const _isc.$UndefinedDateTime(),
    DateTime? validTo = const _isc.$UndefinedDateTime(),
  }) {
    return LineDisruption(
      lineId: lineId ?? this.lineId,
      lineName: lineName ?? this.lineName,
      severity: severity ?? this.severity,
      reason: reason is String? ? reason : this.reason,
      diverted: diverted ?? this.diverted,
      validFrom: validFrom is _isc.UndefinedSentinel
          ? this.validFrom
          : validFrom,
      validTo: validTo is _isc.UndefinedSentinel ? this.validTo : validTo,
    );
  }
}
