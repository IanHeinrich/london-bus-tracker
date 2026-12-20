import 'dart:math' as math;

import 'package:bustracker_client/bustracker_client.dart';

import 'fake_client.dart';

/// The search endpoint over the network fake's catalogue, by the server's
/// rules (`SearchEndpoint` in bustracker_server):
///
/// - a query under [minQueryLength] characters, trimmed, finds nothing;
/// - lines whose name starts with the query, ignoring case, in catalogue
///   order;
/// - up to [maxStops] stops whose name contains the query, ignoring case,
///   or whose NaPTAN id is exactly the query; an exact id first, then
///   nearest (nearLat, nearLon) when both are given, otherwise by name.
///
/// Every query is recorded; [error] is thrown while set.
class FakeSearchEndpoint extends EndpointSearch {
  FakeSearchEndpoint(super.caller, this._network);

  final FakeNetworkEndpoint _network;

  /// Copies of `SearchEndpoint.minQueryLength` and `maxStops`.
  static const minQueryLength = 2;
  static const maxStops = 30;

  /// Thrown by every search while set.
  Object? error;

  /// Every search, in order.
  final queries = <({String query, double? nearLat, double? nearLon})>[];

  @override
  Future<SearchResults> search(
    String query, {
    double? nearLat,
    double? nearLon,
  }) async {
    queries.add((query: query, nearLat: nearLat, nearLon: nearLon));
    final failure = error;
    if (failure != null) throw failure;
    final q = query.trim();
    if (q.length < minQueryLength) {
      return SearchResults(lines: const [], stops: const []);
    }
    final lower = q.toLowerCase();
    final lines = [
      for (final line in _network.busLines)
        if (line.name.toLowerCase().startsWith(lower)) line,
    ];
    final stops = [
      for (final summary in _network.stops.values)
        if (summary.stop.naptanId == q ||
            summary.stop.name.toLowerCase().contains(lower))
          summary,
    ];
    double? away(BusStop s) => nearLat == null || nearLon == null
        ? null
        : math.pow(s.lat - nearLat, 2) +
              math.pow(s.lon - nearLon, 2).toDouble();
    stops.sort((a, b) {
      final exactA = a.stop.naptanId == q ? 0 : 1;
      final exactB = b.stop.naptanId == q ? 0 : 1;
      if (exactA != exactB) return exactA - exactB;
      final awayA = away(a.stop);
      final awayB = away(b.stop);
      if (awayA != null && awayB != null && awayA != awayB) {
        return awayA.compareTo(awayB);
      }
      return a.stop.name.compareTo(b.stop.name);
    });
    return SearchResults(lines: lines, stops: stops.take(maxStops).toList());
  }
}
