import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/network/bounds.dart';
import 'package:bustracker_server/src/features/network/network_index.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// Finding lines and stops by what a rider types.
///
/// Public, within each client's [Limits.calls] and [Limits.search]; a
/// search may throw [RateLimitedException]. It serves only public network
/// data and never anything about who is asking.
class SearchEndpoint extends Endpoint {
  /// Fewest characters, after trimming, that a search needs: one letter
  /// would match most of the network.
  static const int minQueryLength = 2;

  /// Most characters, after trimming, that a search takes: longer than any
  /// stop name, so a longer query could match nothing anyway, and each one
  /// costs a pass over every stop name.
  static const int maxQueryLength = 64;

  /// The most stops one search returns.
  static const int maxStops = 30;

  /// Lines whose public name starts with [query], ignoring case, in
  /// route-number order; and up to [maxStops] stops whose name contains
  /// [query], ignoring case, or whose NaPTAN id is [query], ignoring case.
  /// Both are matched in memory against the network index, so the query
  /// has no wildcards at all.
  ///
  /// Stops come nearest ([nearLat], [nearLon]) first when both are given and
  /// finite, otherwise by name; a stop with exactly [query] as its id comes
  /// first either way. A [query] under [minQueryLength] or over
  /// [maxQueryLength] characters after trimming finds nothing.
  Future<SearchResults> search(
    Session session,
    String query, {
    double? nearLat,
    double? nearLon,
  }) async {
    ClientLimits.shared.admit(session, Limits.search);
    final trimmed = query.trim();
    if (trimmed.length < minQueryLength || trimmed.length > maxQueryLength) {
      return SearchResults(lines: [], stops: []);
    }
    final needle = trimmed.toLowerCase();
    final network = await NetworkIndex.shared.current(session);

    final lines = [
      for (final line in network.lines)
        if (line.name.toLowerCase().startsWith(needle)) line,
    ];

    final exact = network.stopIgnoringCase(trimmed);
    final named = [
      for (final (lowerName, stop) in network.searchableStops)
        if (stop != exact && lowerName.contains(needle)) (lowerName, stop),
    ];
    final List<BusStop> ordered;
    if (nearLat != null &&
        nearLon != null &&
        nearLat.isFinite &&
        nearLon.isFinite) {
      ordered = nearestFirst(
        [for (final (_, stop) in named) stop],
        nearLat,
        nearLon,
        latOf: (s) => s.lat,
        lonOf: (s) => s.lon,
        idOf: (s) => s.naptanId,
      );
    } else {
      named.sort((a, b) {
        final byName = a.$1.compareTo(b.$1);
        return byName != 0 ? byName : a.$2.naptanId.compareTo(b.$2.naptanId);
      });
      ordered = [for (final (_, stop) in named) stop];
    }

    return SearchResults(
      lines: lines,
      stops: [
        for (final stop in [?exact, ...ordered].take(maxStops))
          StopSummary(
            stop: stop,
            lineNames: network.lineNamesAt(stop.naptanId),
          ),
      ],
    );
  }
}
