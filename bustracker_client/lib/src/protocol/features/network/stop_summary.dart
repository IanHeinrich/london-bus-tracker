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
import '../../features/network/bus_stop.dart' as _iolu2bla;

/// A stop and the names of the lines that call at it, for lists of stops.
abstract class StopSummary
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopSummary._({
    required this.stop,
    required this.lineNames,
  });

  factory StopSummary({
    required _iolu2bla.BusStop stop,
    required List<String> lineNames,
  }) = _StopSummaryImpl;

  factory StopSummary.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopSummary(
      stop: _i00kdk3x.Protocol().deserialize<_iolu2bla.BusStop>(
        jsonSerialization['stop'],
      ),
      lineNames: _i00kdk3x.Protocol().deserialize<List<String>>(
        jsonSerialization['lineNames'],
      ),
    );
  }

  _iolu2bla.BusStop stop;

  /// Public route names, e.g. `73` and `N73`, in route-number order.
  List<String> lineNames;

  /// Returns a shallow copy of this [StopSummary]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopSummary copyWith({
    _iolu2bla.BusStop? stop,
    List<String>? lineNames,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopSummary',
      'stop': stop.toJson(),
      'lineNames': lineNames.toJson(),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopSummary',
      'stop': stop.toJsonForProtocol(),
      'lineNames': lineNames.toJson(),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _StopSummaryImpl extends StopSummary {
  _StopSummaryImpl({
    required _iolu2bla.BusStop stop,
    required List<String> lineNames,
  }) : super._(
         stop: stop,
         lineNames: lineNames,
       );

  /// Returns a shallow copy of this [StopSummary]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopSummary copyWith({
    _iolu2bla.BusStop? stop,
    List<String>? lineNames,
  }) {
    return StopSummary(
      stop: stop ?? this.stop.copyWith(),
      lineNames: lineNames ?? this.lineNames.map((e0) => e0).toList(),
    );
  }
}
