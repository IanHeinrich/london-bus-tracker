import 'dart:async';

import 'package:bustracker_flutter/services/foreground_watcher.dart';

/// Asks [ask] at once, then again [interval] after each answer or failure,
/// while the app is in the foreground. In the background nothing is asked
/// for; on coming back it asks at once.
///
/// Only the latest ask counts: the answer to one overtaken by [refresh], by
/// going to the background or by [close] is dropped.
class ForegroundPoller<T> {
  ForegroundPoller({
    required Future<T> Function() ask,
    required Duration interval,
    required void Function(T answer) onAnswer,
    void Function(Object error)? onError,
  }) : _ask = ask,
       _interval = interval,
       _onAnswer = onAnswer,
       _onError = onError;

  final Future<T> Function() _ask;
  final Duration _interval;
  final void Function(T answer) _onAnswer;
  final void Function(Object error)? _onError;

  ForegroundWatcher? _lifecycle;
  Timer? _next;
  int _requests = 0;
  bool _asking = false;

  /// Whether an ask is on its way.
  bool get isAsking => _asking;

  /// Starts polling. Once started, calls do nothing.
  void start() {
    if (_lifecycle != null) return;
    _lifecycle = ForegroundWatcher(onHide: _drop, onShow: refresh);
    refresh();
  }

  /// Asks now, in place of any ask on its way; the next follows [interval]
  /// after the answer. Nothing in the background or while not started.
  void refresh() {
    if (_lifecycle?.isForeground ?? false) unawaited(_poll());
  }

  /// Stops polling for good.
  void close() {
    _drop();
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  Future<void> _poll() async {
    _drop();
    final request = _requests;
    _asking = true;
    final T answer;
    try {
      answer = await _ask();
    } on Object catch (error) {
      if (request != _requests) return;
      _schedule();
      _onError?.call(error);
      return;
    }
    if (request != _requests) return;
    _schedule();
    _onAnswer(answer);
  }

  void _schedule() {
    _asking = false;
    _next = Timer(_interval, _poll);
  }

  void _drop() {
    _next?.cancel();
    _next = null;
    _asking = false;
    _requests++;
  }
}
