import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bustracker_server/src/feeds/tfl/line_status_source.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_client.dart';
import 'package:bustracker_server/src/feeds/tfl/tfl_line_status_parsing.dart';

/// The decoded JSON of the recorded `/Line/Mode/bus/Status` response in
/// `test/fixtures/tfl/`, as a list a test may change.
List<Map<String, Object?>> busLineStatusBody() => [
  for (final line
      in jsonDecode(
            File('test/fixtures/tfl/bus_line_status.json').readAsStringSync(),
          )
          as List)
    Map<String, Object?>.from(line as Map),
];

/// A [LineStatusSource] that answers with the body a test hands it, read by
/// the real parser, with no network.
class FakeLineStatusSource implements LineStatusSource {
  /// The response body, as TfL would send it.
  List<Map<String, Object?>> body = busLineStatusBody();

  /// When set, every request fails as TfL being down would.
  bool failing = false;

  /// When set, every request waits for it before answering.
  Completer<void>? gate;

  /// How many times the statuses were asked for.
  int requests = 0;

  @override
  Future<List<ListedLineStatus>> busStatuses() async {
    requests++;
    await gate?.future;
    if (failing) {
      throw TflRequestException(
        'HTTP 503',
        url: Uri.parse('https://api.tfl.gov.uk/Line/Mode/bus/Status'),
        statusCode: 503,
      );
    }
    return parseLineStatuses([...body]);
  }
}
