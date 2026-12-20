import 'dart:async';

import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:flutter/foundation.dart';

/// Runs [ask] again [delay] after each [schedule], while the app is in the
/// foreground. A retry due in the background waits, and runs as soon as the
/// app comes back.
class ForegroundRetry {
  ForegroundRetry({required this.delay, required this.ask});

  final Duration delay;
  final VoidCallback ask;

  ForegroundWatcher? _lifecycle;
  Timer? _timer;

  /// Whether a retry is still to run.
  bool get isPending => _lifecycle != null;

  /// Runs [ask] once after [delay], in place of any retry still to run.
  void schedule() {
    cancel();
    final lifecycle = _lifecycle = ForegroundWatcher(
      onHide: () => _timer?.cancel(),
      onShow: _run,
    );
    if (lifecycle.isForeground) _timer = Timer(delay, _run);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  void _run() {
    cancel();
    ask();
  }
}
