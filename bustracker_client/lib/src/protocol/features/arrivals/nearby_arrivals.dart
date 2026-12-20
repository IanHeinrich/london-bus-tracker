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
import '../../features/arrivals/stop_arrivals.dart' as _iqhah6mb;

/// The arrivals at a batch of Nearby stops, and how long the app should
/// wait before asking again: the server lengthens it when TfL demand is
/// high.
abstract class NearbyArrivals
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  NearbyArrivals._({
    required this.stops,
    required this.refreshSeconds,
  });

  factory NearbyArrivals({
    required List<_iqhah6mb.StopArrivals?> stops,
    required int refreshSeconds,
  }) = _NearbyArrivalsImpl;

  factory NearbyArrivals.fromJson(Map<String, dynamic> jsonSerialization) {
    return NearbyArrivals(
      stops: _i00kdk3x.Protocol().deserialize<List<_iqhah6mb.StopArrivals?>>(
        jsonSerialization['stops'],
      ),
      refreshSeconds: jsonSerialization['refreshSeconds'] as int,
    );
  }

  /// One entry per stop asked for, in the order asked; null when that
  /// stop's arrivals are unavailable.
  List<_iqhah6mb.StopArrivals?> stops;

  /// Seconds until the next refresh. The app adds its own jitter.
  int refreshSeconds;

  /// Returns a shallow copy of this [NearbyArrivals]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  NearbyArrivals copyWith({
    List<_iqhah6mb.StopArrivals?>? stops,
    int? refreshSeconds,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'NearbyArrivals',
      'stops': stops.toJson(valueToJson: (v) => v?.toJson()),
      'refreshSeconds': refreshSeconds,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'NearbyArrivals',
      'stops': stops.toJson(valueToJson: (v) => v?.toJsonForProtocol()),
      'refreshSeconds': refreshSeconds,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _NearbyArrivalsImpl extends NearbyArrivals {
  _NearbyArrivalsImpl({
    required List<_iqhah6mb.StopArrivals?> stops,
    required int refreshSeconds,
  }) : super._(
         stops: stops,
         refreshSeconds: refreshSeconds,
       );

  /// Returns a shallow copy of this [NearbyArrivals]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  NearbyArrivals copyWith({
    List<_iqhah6mb.StopArrivals?>? stops,
    int? refreshSeconds,
  }) {
    return NearbyArrivals(
      stops: stops ?? this.stops.map((e0) => e0?.copyWith()).toList(),
      refreshSeconds: refreshSeconds ?? this.refreshSeconds,
    );
  }
}
