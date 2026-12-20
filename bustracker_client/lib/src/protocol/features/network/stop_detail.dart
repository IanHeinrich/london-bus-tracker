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
import '../../features/network/stop_line.dart' as _icw3pcay;

/// A stop and every line that calls at it.
abstract class StopDetail
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopDetail._({
    required this.stop,
    required this.lines,
  });

  factory StopDetail({
    required _iolu2bla.BusStop stop,
    required List<_icw3pcay.StopLine> lines,
  }) = _StopDetailImpl;

  factory StopDetail.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopDetail(
      stop: _i00kdk3x.Protocol().deserialize<_iolu2bla.BusStop>(
        jsonSerialization['stop'],
      ),
      lines: _i00kdk3x.Protocol().deserialize<List<_icw3pcay.StopLine>>(
        jsonSerialization['lines'],
      ),
    );
  }

  _iolu2bla.BusStop stop;

  /// In route-number order, outbound before inbound.
  List<_icw3pcay.StopLine> lines;

  /// Returns a shallow copy of this [StopDetail]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopDetail copyWith({
    _iolu2bla.BusStop? stop,
    List<_icw3pcay.StopLine>? lines,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopDetail',
      'stop': stop.toJson(),
      'lines': lines.toJson(valueToJson: (v) => v.toJson()),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopDetail',
      'stop': stop.toJsonForProtocol(),
      'lines': lines.toJson(valueToJson: (v) => v.toJsonForProtocol()),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _StopDetailImpl extends StopDetail {
  _StopDetailImpl({
    required _iolu2bla.BusStop stop,
    required List<_icw3pcay.StopLine> lines,
  }) : super._(
         stop: stop,
         lines: lines,
       );

  /// Returns a shallow copy of this [StopDetail]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopDetail copyWith({
    _iolu2bla.BusStop? stop,
    List<_icw3pcay.StopLine>? lines,
  }) {
    return StopDetail(
      stop: stop ?? this.stop.copyWith(),
      lines: lines ?? this.lines.map((e0) => e0.copyWith()).toList(),
    );
  }
}
