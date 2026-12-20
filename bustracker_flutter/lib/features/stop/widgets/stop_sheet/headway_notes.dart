import 'package:bustracker_client/bustracker_client.dart';
import 'package:bustracker_core/bustracker_core.dart'
    show LoneGap, StopHeadway, TogetherThenGap, stopHeadways;
import 'package:bustracker_flutter/features/route/widgets/route_sheet/strip_placement.dart';

/// The key [headwayNotes] holds [arrival]'s note under.
String headwayKeyOf(StopArrival arrival) =>
    '${arrival.plate}:${arrival.tripId}';

/// The notes on the waits after [answer]'s arrivals, by [headwayKeyOf] the
/// arrival each follows, each line and direction apart.
Map<String, String> headwayNotes(StopArrivals answer) {
  final groups =
      <(String, RouteDirection?), List<({String key, DateTime expected})>>{};
  for (final arrival in answer.arrivals) {
    groups
        .putIfAbsent(
          (arrival.lineId.toLowerCase(), arrival.direction),
          () => [],
        )
        .add((key: headwayKeyOf(arrival), expected: arrival.expectedArrival));
  }
  return {
    for (final due in groups.values)
      for (final note in stopHeadways(due, now: answer.serverTime))
        note.afterKey: describeHeadway(note),
  };
}

/// "Two together, then 16 min gap", "Three together, then nothing for
/// 25+ min" or "16 min gap after this one".
String describeHeadway(StopHeadway note) => switch (note) {
  TogetherThenGap(:final count, :final gap?) =>
    '${_together(count)}, then ${gapMinutes(gap)} min gap',
  TogetherThenGap(:final count, :final nothingFor) =>
    '${_together(count)}, then nothing for '
        '${gapMinutes(nothingFor ?? Duration.zero)}+ min',
  LoneGap(:final gap) => '${gapMinutes(gap)} min gap after this one',
};

String _together(int count) {
  const words = ['Two', 'Three', 'Four', 'Five', 'Six'];
  final word = count >= 2 && count - 2 < words.length
      ? words[count - 2]
      : '$count';
  return '$word together';
}
