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

/// The stops in a viewport, nearest the centre first.
abstract class StopsInBounds
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  StopsInBounds._({
    required this.stops,
    required this.truncated,
  });

  factory StopsInBounds({
    required List<_iolu2bla.BusStop> stops,
    required bool truncated,
  }) = _StopsInBoundsImpl;

  factory StopsInBounds.fromJson(Map<String, dynamic> jsonSerialization) {
    return StopsInBounds(
      stops: _i00kdk3x.Protocol().deserialize<List<_iolu2bla.BusStop>>(
        jsonSerialization['stops'],
      ),
      truncated: _isc.BoolJsonExtension.fromJson(
        jsonSerialization['truncated'],
      ),
    );
  }

  List<_iolu2bla.BusStop> stops;

  /// True when the box held more stops than the cap and the farthest from
  /// its centre were left out. The app should zoom in to see them all.
  bool truncated;

  /// Returns a shallow copy of this [StopsInBounds]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  StopsInBounds copyWith({
    List<_iolu2bla.BusStop>? stops,
    bool? truncated,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'StopsInBounds',
      'stops': stops.toJson(valueToJson: (v) => v.toJson()),
      'truncated': truncated,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'StopsInBounds',
      'stops': stops.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'truncated': truncated,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _StopsInBoundsImpl extends StopsInBounds {
  _StopsInBoundsImpl({
    required List<_iolu2bla.BusStop> stops,
    required bool truncated,
  }) : super._(
         stops: stops,
         truncated: truncated,
       );

  /// Returns a shallow copy of this [StopsInBounds]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  StopsInBounds copyWith({
    List<_iolu2bla.BusStop>? stops,
    bool? truncated,
  }) {
    return StopsInBounds(
      stops: stops ?? this.stops.map((e0) => e0.copyWith()).toList(),
      truncated: truncated ?? this.truncated,
    );
  }
}
