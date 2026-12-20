import 'package:bustracker_core/bustracker_core.dart' show MonotonicClock;
import 'package:flutter/foundation.dart';

/// The server's time, counted on from one of its answers: what its clock
/// said in the answer ([serverTime]), plus the time since the answer
/// arrived, on the device's monotonic clock. Never the device's own time of
/// day, which may be wrong. Made as the answer arrives.
@immutable
class AnswerTime {
  AnswerTime(this.serverTime, MonotonicClock clock)
    : _clock = clock,
      _receivedAt = clock.now();

  final DateTime serverTime;
  final MonotonicClock _clock;
  final DateTime _receivedAt;

  /// The time since the answer arrived.
  Duration get sinceArrival => _clock.now().difference(_receivedAt);

  /// The server's time now.
  DateTime now() => serverTime.add(sinceArrival);

  /// How long ago the server's [time] is now. Never negative.
  Duration ageOf(DateTime time) {
    final age = now().difference(time);
    return age.isNegative ? Duration.zero : age;
  }
}
