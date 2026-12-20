import 'dart:async';

/// Whether anyone is watching the live map, so the poller knows whether to
/// spend the bandwidth (about 1 MB per BODS poll).
///
/// A one-off caller, such as an arrivals answer, calls [touch]. An open live stream
/// calls [hold] when it opens and [release] when it closes. Demand is active
/// while any hold is open, and for [grace] after the later of the last touch
/// and the last release.
class LiveDemand {
  LiveDemand(this._clock, {this.grace = defaultGrace});

  /// Long enough to bridge a watcher's brief absence, short enough that an
  /// idle server soon stops fetching.
  static const Duration defaultGrace = Duration(minutes: 2);

  final DateTime Function() _clock;

  /// How long demand lasts after the last [touch] or [release].
  final Duration grace;

  DateTime? _lastTouch;
  int _holds = 0;
  Completer<void>? _waiting;

  /// Records that someone is watching now, and wakes a waiting poller.
  void touch() {
    _lastTouch = _clock();
    final waiting = _waiting;
    _waiting = null;
    waiting?.complete();
  }

  /// Keeps demand active until a matching [release], and wakes a waiting
  /// poller.
  void hold() {
    _holds++;
    touch();
  }

  /// Ends one [hold]. Once the last is released, demand lasts for [grace].
  void release() {
    if (_holds == 0) throw StateError('release() without a matching hold()');
    _holds--;
    _lastTouch = _clock();
  }

  /// Whether any [hold] is open or the last [touch] or [release] was within
  /// [grace] of now.
  bool get isActive {
    if (_holds > 0) return true;
    final last = _lastTouch;
    return last != null && _clock().difference(last) <= grace;
  }

  /// Completes at the next [touch] or [hold].
  Future<void> get nextTouch => (_waiting ??= Completer<void>()).future;
}
