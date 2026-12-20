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

/// What one app wants from its live stream: the buses in its viewport,
/// optionally only some lines' buses, plus the bus it is following.
///
/// Each one sent replaces the last, and the server answers with a fresh
/// snapshot.
abstract class LiveSubscription
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  LiveSubscription._({
    required this.minLat,
    required this.minLon,
    required this.maxLat,
    required this.maxLon,
    required this.zoom,
    this.lineIds,
    this.lineId,
    this.focusedPlate,
  });

  factory LiveSubscription({
    required double minLat,
    required double minLon,
    required double maxLat,
    required double maxLon,
    required double zoom,
    List<String>? lineIds,
    String? lineId,
    String? focusedPlate,
  }) = _LiveSubscriptionImpl;

  factory LiveSubscription.fromJson(Map<String, dynamic> jsonSerialization) {
    return LiveSubscription(
      minLat: (jsonSerialization['minLat'] as num).toDouble(),
      minLon: (jsonSerialization['minLon'] as num).toDouble(),
      maxLat: (jsonSerialization['maxLat'] as num).toDouble(),
      maxLon: (jsonSerialization['maxLon'] as num).toDouble(),
      zoom: (jsonSerialization['zoom'] as num).toDouble(),
      lineIds: jsonSerialization['lineIds'] == null
          ? null
          : _i00kdk3x.Protocol().deserialize<List<String>>(
              jsonSerialization['lineIds'],
            ),
      lineId: jsonSerialization['lineId'] as String?,
      focusedPlate: jsonSerialization['focusedPlate'] as String?,
    );
  }

  /// The viewport: refused when inverted, out of range or, without lines,
  /// larger than 0.2 degrees of latitude by 0.3 of longitude.
  double minLat;

  double minLon;

  double maxLat;

  double maxLon;

  /// The map's zoom level. Not used to filter yet.
  double zoom;

  /// Only these lines' buses, e.g. `73` or `N73`, when set and not empty: at
  /// most 20. A viewport of any size is accepted with lines, since a line's
  /// buses are few; the viewport still orders them for the cap.
  List<String>? lineIds;

  /// Only this line's buses, when set and `lineIds` is not. The same as
  /// `lineIds` with this one line.
  String? lineId;

  /// The plate of the bus being followed. It is sent even when outside the
  /// viewport or on another line.
  String? focusedPlate;

  /// Returns a shallow copy of this [LiveSubscription]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  LiveSubscription copyWith({
    double? minLat,
    double? minLon,
    double? maxLat,
    double? maxLon,
    double? zoom,
    List<String>? lineIds = const _isc.$UndefinedList<String>(),
    String? lineId,
    String? focusedPlate,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'LiveSubscription',
      'minLat': minLat,
      'minLon': minLon,
      'maxLat': maxLat,
      'maxLon': maxLon,
      'zoom': zoom,
      if (lineIds != null) 'lineIds': lineIds?.toJson(),
      if (lineId != null) 'lineId': lineId,
      if (focusedPlate != null) 'focusedPlate': focusedPlate,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'LiveSubscription',
      'minLat': minLat,
      'minLon': minLon,
      'maxLat': maxLat,
      'maxLon': maxLon,
      'zoom': zoom,
      if (lineIds != null) 'lineIds': lineIds?.toJson(),
      if (lineId != null) 'lineId': lineId,
      if (focusedPlate != null) 'focusedPlate': focusedPlate,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _Undefined {}

class _LiveSubscriptionImpl extends LiveSubscription {
  _LiveSubscriptionImpl({
    required double minLat,
    required double minLon,
    required double maxLat,
    required double maxLon,
    required double zoom,
    List<String>? lineIds,
    String? lineId,
    String? focusedPlate,
  }) : super._(
         minLat: minLat,
         minLon: minLon,
         maxLat: maxLat,
         maxLon: maxLon,
         zoom: zoom,
         lineIds: lineIds,
         lineId: lineId,
         focusedPlate: focusedPlate,
       );

  /// Returns a shallow copy of this [LiveSubscription]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  LiveSubscription copyWith({
    double? minLat,
    double? minLon,
    double? maxLat,
    double? maxLon,
    double? zoom,
    List<String>? lineIds = const _isc.$UndefinedList<String>(),
    Object? lineId = _Undefined,
    Object? focusedPlate = _Undefined,
  }) {
    return LiveSubscription(
      minLat: minLat ?? this.minLat,
      minLon: minLon ?? this.minLon,
      maxLat: maxLat ?? this.maxLat,
      maxLon: maxLon ?? this.maxLon,
      zoom: zoom ?? this.zoom,
      lineIds: lineIds is _isc.UndefinedSentinel
          ? this.lineIds?.map((e0) => e0).toList()
          : lineIds,
      lineId: lineId is String? ? lineId : this.lineId,
      focusedPlate: focusedPlate is String? ? focusedPlate : this.focusedPlate,
    );
  }
}
