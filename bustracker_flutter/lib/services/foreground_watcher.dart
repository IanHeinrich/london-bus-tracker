import 'package:bustracker_flutter/services/foreground_watcher_stub.dart'
    if (dart.library.js_interop) 'package:bustracker_flutter/services/foreground_watcher_web.dart';
import 'package:flutter/widgets.dart';

/// Whether the app is in front of the rider, for the services that pause
/// in the background, in place of [AppLifecycleListener]'s `onShow` and
/// `onHide`.
///
/// The app is in front while Flutter's lifecycle is resumed or inactive
/// (inactive is still on screen: a dialog or the app switcher over it, and
/// a state not yet reported, as in a test, counts as resumed) and, on the
/// web, the page is visible. Flutter's web engine reports a window's blur
/// and focus as inactive and resumed whatever the page's visibility, and a
/// phone can deliver them while the page is still hidden: Flutter alone
/// would show the app in the background and miss the real return. So this
/// looks again on every lifecycle change and, on the web, on the page's
/// `visibilitychange` and `pageshow` (a restore from the back-forward
/// cache), and calls [onShow] or [onHide] only when [isForeground] flips.
/// Off the web the page always counts as visible.
class ForegroundWatcher {
  ForegroundWatcher({this.onShow, this.onHide})
    : _state = WidgetsBinding.instance.lifecycleState {
    _foreground = _inFront();
    _lifecycle = AppLifecycleListener(onStateChange: _onStateChange);
    _stopWatchingPage = watchPage(_update);
    _watchers.add(this);
  }

  /// Called when the app comes to the front.
  final VoidCallback? onShow;

  /// Called when the app leaves the front.
  final VoidCallback? onHide;

  /// Every watcher not yet disposed, for [debugPageChanged].
  static final _watchers = <ForegroundWatcher>{};

  /// Stands in for the page's visibility while set, as a test's browser.
  @visibleForTesting
  static bool? debugPageVisible;

  /// Tells every watcher the page's visibility may have changed, as the
  /// browser's events do.
  @visibleForTesting
  static void debugPageChanged() {
    for (final watcher in _watchers.toList()) {
      watcher._update();
    }
  }

  late final AppLifecycleListener _lifecycle;
  late final void Function() _stopWatchingPage;
  AppLifecycleState? _state;
  late bool _foreground;
  bool _disposed = false;

  /// Whether the app is in front of the rider now.
  bool get isForeground => _foreground;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _watchers.remove(this);
    _stopWatchingPage();
    _lifecycle.dispose();
  }

  void _onStateChange(AppLifecycleState state) {
    _state = state;
    _update();
  }

  void _update() {
    if (_disposed) return;
    final foreground = _inFront();
    if (foreground == _foreground) return;
    _foreground = foreground;
    if (foreground) {
      onShow?.call();
    } else {
      onHide?.call();
    }
  }

  bool _inFront() {
    final state = _state;
    final shown =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    return shown && (debugPageVisible ?? pageVisible());
  }
}
