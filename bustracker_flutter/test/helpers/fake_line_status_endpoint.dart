import 'package:bustracker_client/bustracker_client.dart';

import 'fake_client.dart';

/// The line status endpoint of the fake server: the disruptions it holds
/// are [held], and it answers for the lines asked about, by line id (lower
/// case), stamped with [FakeClient.now]. Every request is recorded, and
/// [error] fails calls while set; [unavailable] answers null, as the server
/// does when it holds nothing and TfL cannot be reached.
class FakeLineStatusEndpoint extends EndpointLineStatus {
  FakeLineStatusEndpoint(super.caller);

  /// Every disruption in force, whichever line.
  final held = <LineDisruption>[];

  /// Thrown by every call while set.
  Object? error;

  /// Whether calls answer null while no error is set.
  bool unavailable = false;

  /// Every request's line ids, in order.
  final requests = <List<String>>[];

  @override
  Future<LineStatuses?> disruptions(List<String> lineIds) async {
    requests.add(List.of(lineIds));
    final failure = error;
    if (failure != null) throw failure;
    if (unavailable) return null;
    final now = (caller as FakeClient).now;
    final asked = {for (final id in lineIds) id.trim().toLowerCase()};
    return LineStatuses(
      serverTime: now,
      fetchedAt: now,
      disruptions: [
        for (final disruption in held)
          if (asked.contains(disruption.lineId.toLowerCase())) disruption,
      ],
    );
  }
}
