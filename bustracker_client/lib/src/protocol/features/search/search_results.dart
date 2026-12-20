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
import '../../features/network/bus_line.dart' as _ihffughx;
import '../../features/network/stop_summary.dart' as _ijf0vrlr;

/// What a search found: lines and stops, each empty when nothing matched.
abstract class SearchResults
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  SearchResults._({
    required this.lines,
    required this.stops,
  });

  factory SearchResults({
    required List<_ihffughx.BusLine> lines,
    required List<_ijf0vrlr.StopSummary> stops,
  }) = _SearchResultsImpl;

  factory SearchResults.fromJson(Map<String, dynamic> jsonSerialization) {
    return SearchResults(
      lines: _i00kdk3x.Protocol().deserialize<List<_ihffughx.BusLine>>(
        jsonSerialization['lines'],
      ),
      stops: _i00kdk3x.Protocol().deserialize<List<_ijf0vrlr.StopSummary>>(
        jsonSerialization['stops'],
      ),
    );
  }

  /// Lines whose public name starts with the query, in route-number order.
  List<_ihffughx.BusLine> lines;

  /// Stops matching the query, nearest the caller first when a position was
  /// given, otherwise by name.
  List<_ijf0vrlr.StopSummary> stops;

  /// Returns a shallow copy of this [SearchResults]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  SearchResults copyWith({
    List<_ihffughx.BusLine>? lines,
    List<_ijf0vrlr.StopSummary>? stops,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'SearchResults',
      'lines': lines.toJson(valueToJson: (v) => v.toJson()),
      'stops': stops.toJson(valueToJson: (v) => v.toJson()),
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'SearchResults',
      'lines': lines.toJson(valueToJson: (v) => v.toJsonForProtocol()),
      'stops': stops.toJson(valueToJson: (v) => v.toJsonForProtocol()),
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _SearchResultsImpl extends SearchResults {
  _SearchResultsImpl({
    required List<_ihffughx.BusLine> lines,
    required List<_ijf0vrlr.StopSummary> stops,
  }) : super._(
         lines: lines,
         stops: stops,
       );

  /// Returns a shallow copy of this [SearchResults]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  SearchResults copyWith({
    List<_ihffughx.BusLine>? lines,
    List<_ijf0vrlr.StopSummary>? stops,
  }) {
    return SearchResults(
      lines: lines ?? this.lines.map((e0) => e0.copyWith()).toList(),
      stops: stops ?? this.stops.map((e0) => e0.copyWith()).toList(),
    );
  }
}
