import 'dart:collection';

import 'package:bustracker_core/src/display/display_tuning.dart';

/// Estimates how far the server's clock is ahead of the device's, so the
/// app can animate against the server's `recordedAt` times.
///
/// Device times must come from a [MonotonicClock], never [DateTime.now]:
/// with a device clock that cannot jump, the true offset only moves by the
/// two clocks' drift, parts per million, so every change in the estimate is
/// network noise and is followed gently.
///
/// Each message carries the server's clock when it was sent. Received at
/// device time `d`, a message stamped `s` gives the sample `s - d`, which is
/// the true offset minus the message's network delay. Delay is never
/// negative, so every sample is at most the true offset, and the largest
/// sample, from the least-delayed message, is the closest. The estimate
/// ([offset]) is the largest sample within [DisplayTuning.clockWindow]; a
/// late message, or a run of them, gives smaller samples and changes
/// nothing.
///
/// The first sample is applied at once. After that the applied offset
/// ([offsetAt]) only slews: up to a larger estimate at no more than
/// [DisplayTuning.clockSlewUpRate], down (when the best sample ages out of
/// the window) at no more than [DisplayTuning.clockSlewDownRate]. Both are
/// below 1, so [toServerTime] never runs backwards, and jumps only
/// forwards, by one exception: a sample more than
/// [DisplayTuning.clockStepAhead] above the applied offset is applied at
/// once. No delay can make a sample too large, so such a sample means the
/// device clock lost time, as a page's clock does while a phone browser
/// has it frozen, and slewing would hold every bus still for ten times as
/// long as the clock was stopped.
class ClockSkew {
  /// Creates an estimator with no samples, working to [tuning].
  ClockSkew({this.tuning = const DisplayTuning()});

  /// The window and slew rates this estimator uses.
  final DisplayTuning tuning;

  // (device receive time, sample) in microseconds, oldest first.
  final ListQueue<(int, int)> _samples = ListQueue();

  bool _hasEstimate = false;
  int _target = 0;
  int _from = 0;
  int _changedAt = 0;

  /// Takes one message's [serverTime], received at [deviceReceiveTime] by
  /// a [MonotonicClock].
  ///
  /// A [deviceReceiveTime] before the previous one breaks the monotonic
  /// contract and is ignored.
  void observe(DateTime serverTime, DateTime deviceReceiveTime) {
    final device = deviceReceiveTime.microsecondsSinceEpoch;
    if (_samples.isNotEmpty && device < _samples.last.$1) return;
    _samples.addLast((device, serverTime.microsecondsSinceEpoch - device));
    final oldest = device - tuning.clockWindow.inMicroseconds;
    while (_samples.first.$1 < oldest) {
      _samples.removeFirst();
    }
    var best = _samples.first.$2;
    for (final (_, s) in _samples) {
      if (s > best) best = s;
    }
    if (_hasEstimate && best == _target) return;
    final applied = _appliedAt(device);
    final ahead = best - applied;
    final atOnce =
        !_hasEstimate ||
        (ahead > 0 && ahead > tuning.clockStepAhead.inMicroseconds);
    _hasEstimate = true;
    _from = atOnce ? best : applied;
    _target = best;
    _changedAt = device;
  }

  /// Whether any sample has been taken.
  bool get hasEstimate => _hasEstimate;

  /// The current estimate of server time minus device time: the largest
  /// sample in the window. Zero before any sample.
  Duration get offset => Duration(microseconds: _target);

  /// The offset [toServerTime] applies at [deviceNow]: slewing from the
  /// offset applied when the estimate last changed towards [offset]. Zero
  /// before any sample.
  Duration offsetAt(DateTime deviceNow) =>
      Duration(microseconds: _appliedAt(deviceNow.microsecondsSinceEpoch));

  /// The server's clock at the device time [deviceNow], read from a
  /// [MonotonicClock], in UTC.
  DateTime toServerTime(DateTime deviceNow) {
    final device = deviceNow.microsecondsSinceEpoch;
    return DateTime.fromMicrosecondsSinceEpoch(
      device + _appliedAt(device),
      isUtc: true,
    );
  }

  /// Forgets every sample, as if newly created. Do this with a new
  /// [MonotonicClock] when the app returns to the foreground.
  void reset() {
    _samples.clear();
    _hasEstimate = false;
    _target = 0;
    _from = 0;
    _changedAt = 0;
  }

  int _appliedAt(int device) {
    final diff = _target - _from;
    if (diff == 0) return _target;
    final elapsed = device - _changedAt;
    if (elapsed <= 0) return _from;
    final rate = diff > 0 ? tuning.clockSlewUpRate : tuning.clockSlewDownRate;
    final reach = elapsed * rate;
    if (diff.abs() <= reach) return _target;
    return diff > 0 ? _from + reach.floor() : _from - reach.floor();
  }
}
