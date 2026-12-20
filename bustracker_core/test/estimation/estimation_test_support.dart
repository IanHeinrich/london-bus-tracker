import 'package:bustracker_core/src/estimation/along_track_estimator.dart';

import '../support/time.dart';

export '../support/time.dart';

/// An observation of arc length [s] metres, [seconds] after [origin].
AlongTrackObservation fix(num seconds, double s) =>
    AlongTrackObservation(at(seconds), s);
