import 'network_source.dart';
import 'tfl_client.dart';
import 'tfl_network_parsing.dart';

/// [NetworkSource] over the TfL Unified API.
///
/// A full refresh is one line list plus two sequence calls per line, about
/// 1,400 requests; [TflClient] paces them.
class TflNetworkSource implements NetworkSource {
  const TflNetworkSource(this._client);

  final TflClient _client;

  @override
  Future<List<NetworkLine>> busLines() async =>
      parseLines(await _client.getJson(const ['Line', 'Mode', 'bus']));

  @override
  Future<RouteSequence> routeSequence(
    String lineId,
    TravelDirection direction,
  ) async {
    final json = await _client.getJson([
      'Line',
      lineId,
      'Route',
      'Sequence',
      direction.name,
    ]);
    return parseRouteSequence(json, lineId: lineId, direction: direction);
  }
}
