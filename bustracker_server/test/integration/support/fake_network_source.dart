import 'dart:convert';
import 'dart:io';

import 'package:bustracker_server/src/feeds/tfl/network_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_network_parsing.dart';

/// The decoded JSON of a recorded TfL response in `test/fixtures/tfl/`.
Object? tflFixture(String name) =>
    jsonDecode(File('test/fixtures/tfl/$name').readAsStringSync());

/// Route 73 in [direction], parsed from the recorded responses. [lineId]
/// replays the same route under another line's id.
RouteSequence route73(TravelDirection direction, {String lineId = '73'}) =>
    parseRouteSequence(
      tflFixture('line73_seq_${direction.name}_full.json'),
      lineId: lineId,
      direction: direction,
    );

/// A small hand-made branching route, outbound only, as line `syn`.
///
/// Three fragments: a trunk (SYNT1-3) then branch A north (SYNA1-3) or
/// branch B east (SYNB1-2). The ordered routes list trunk+B first and the
/// longer trunk+A second. The first lineString runs trunk+B with more points
/// than the second, which runs trunk+A.
RouteSequence syntheticBranching() => parseRouteSequence(
  tflFixture('synthetic_branching_outbound.json'),
  lineId: 'syn',
  direction: TravelDirection.outbound,
);

/// A [NetworkSource] that replays what a test hands it, with no network.
///
/// Starts with route 73 as recorded, both directions. A line with no
/// sequence set answers an empty one, as TfL does for a direction a route
/// does not run. A line in [failingLines] throws for every sequence.
class FakeNetworkSource implements NetworkSource {
  FakeNetworkSource() {
    lines.addAll(parseLines(tflFixture('line73_meta.json')));
    for (final direction in TravelDirection.values) {
      setSequence(route73(direction));
    }
  }

  final List<NetworkLine> lines = [];

  final Map<String, RouteSequence> _sequences = {};

  final Set<String> failingLines = {};

  /// Every sequence request, as `lineId/direction`, in order.
  final List<String> requested = [];

  void setSequence(RouteSequence sequence) =>
      _sequences['${sequence.lineId}/${sequence.direction.name}'] = sequence;

  @override
  Future<List<NetworkLine>> busLines() async => List.of(lines);

  @override
  Future<RouteSequence> routeSequence(
    String lineId,
    TravelDirection direction,
  ) async {
    final key = '$lineId/${direction.name}';
    requested.add(key);
    if (failingLines.contains(lineId)) {
      throw TflRequestException(
        'HTTP 500',
        url: Uri.parse('https://api.tfl.gov.uk/Line/$key'),
        statusCode: 500,
      );
    }
    return _sequences[key] ??
        RouteSequence(
          lineId: lineId,
          direction: direction,
          stopSequences: const [],
          lineStrings: const [],
        );
  }
}
