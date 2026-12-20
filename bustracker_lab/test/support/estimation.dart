import 'package:bustracker_core/bustracker_core.dart';

/// A fixed origin so every test is independent of the wall clock.
final DateTime origin = DateTime.utc(2026, 12, 6, 10);

/// The time [seconds] after [origin].
DateTime at(int seconds) => origin.add(Duration(seconds: seconds));

/// An observation of arc length [s] metres, [seconds] after [origin].
AlongTrackObservation fix(int seconds, double s) =>
    AlongTrackObservation(at(seconds), s);
