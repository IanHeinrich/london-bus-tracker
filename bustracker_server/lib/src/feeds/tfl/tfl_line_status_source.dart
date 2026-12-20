import 'line_status_source.dart';
import 'tfl_client.dart';
import 'tfl_line_status_parsing.dart';

/// [LineStatusSource] over the TfL Unified API: one request for every bus
/// line.
class TflLineStatusSource implements LineStatusSource {
  const TflLineStatusSource(this._client);

  final TflClient _client;

  @override
  Future<List<ListedLineStatus>> busStatuses() async => parseLineStatuses(
    await _client.getJson(const ['Line', 'Mode', 'bus', 'Status']),
  );
}
