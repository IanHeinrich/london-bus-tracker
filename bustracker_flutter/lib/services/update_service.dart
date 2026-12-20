import 'dart:async';

import 'package:bustracker_flutter/services/foreground_watcher.dart';
import 'package:bustracker_flutter/services/update_service_stub.dart'
    if (dart.library.js_interop) 'package:bustracker_flutter/services/update_service_web.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:stacked/stacked.dart';

/// The live web app's version and the page's reload, at the app's edge, so
/// that tests never touch the browser.
abstract interface class UpdateSource {
  /// The version the web host serves now (`/version.json`'s `version`),
  /// asked for past every cache. Throws when it cannot be had.
  Future<String?> liveVersion();

  /// Reloads the page, which loads the version served now.
  void reload();
}

/// Lets an open tab or home-screen app pick up a new release (web only).
///
/// The build this is, `--dart-define=APP_BUILD` (`v0.1.8`), is compared
/// with the version the host serves (`0.1.8`) each time the app comes back
/// to the foreground and every [checkInterval] while it is in it. A dev
/// build, with no APP_BUILD, never checks; off the web there is nothing to
/// ask. A check that fails is ignored until the next.
///
/// A newer version found as the app comes back after at least
/// [reloadAfterHidden] away reloads the page at once: the rider was not in
/// the middle of anything. Otherwise it is offered once per version
/// ([available]), for the rider to [reload] when they choose.
///
/// Time away is measured on [now], the device's wall clock by default: a
/// phone that froze the page does not run a stopwatch while it sleeps.
class UpdateService with ListenableServiceMixin {
  UpdateService({
    UpdateSource? source,
    String? build,
    DateTime Function()? now,
  }) : _source = source ?? platformUpdateSource(),
       _build = _bare(build ?? const String.fromEnvironment('APP_BUILD')),
       _now = now ?? DateTime.now;

  /// How often the version is checked while the app is in the foreground.
  static const checkInterval = Duration(minutes: 10);

  /// How long away counts as long enough to reload on coming back.
  static const reloadAfterHidden = Duration(minutes: 5);

  final UpdateSource _source;
  final String _build;
  final DateTime Function() _now;

  ForegroundWatcher? _lifecycle;
  Timer? _timer;
  DateTime? _hiddenAt;
  String? _available;
  final _offered = <String>{};

  /// A newer version to offer, until the rider reloads or puts it off.
  String? get available => _available;

  /// Starts checking, unless this is a dev build. Once started, calls do
  /// nothing until [stop].
  void start() {
    if (_build.isEmpty || _lifecycle != null) return;
    final watcher = _lifecycle = ForegroundWatcher(
      onHide: _onHide,
      onShow: _onShow,
    );
    // A page opened or restored in the background starts as if just hidden,
    // so its first return can reload at once.
    if (watcher.isForeground) {
      _schedule();
    } else {
      _onHide();
    }
  }

  /// Stops checking.
  void stop() {
    _lifecycle?.dispose();
    _lifecycle = null;
    _timer?.cancel();
    _timer = null;
  }

  /// Loads the new version now.
  void reload() => _source.reload();

  /// The rider put the offer off; it is not made again for this version.
  void dismiss() {
    if (_available == null) return;
    _available = null;
    notifyListeners();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(checkInterval, (_) => unawaited(_check()));
  }

  void _onHide() {
    _hiddenAt = _now();
    _timer?.cancel();
    _timer = null;
  }

  void _onShow() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    final away = hiddenAt == null ? Duration.zero : _now().difference(hiddenAt);
    _schedule();
    unawaited(_check(reloadIfNewer: away >= reloadAfterHidden));
  }

  Future<void> _check({bool reloadIfNewer = false}) async {
    final String? live;
    try {
      live = await _source.liveVersion();
    } on Object {
      return;
    }
    if (live == null || !isNewer(_bare(live), _build)) return;
    if (reloadIfNewer) {
      _source.reload();
      return;
    }
    if (!_offered.add(live)) return;
    _available = live;
    notifyListeners();
  }

  /// Whether [live] is a later version than [build]: by its numbers
  /// (major, minor, patch) where both have them, else whenever they differ.
  @visibleForTesting
  static bool isNewer(String live, String build) {
    final a = _numbers(live);
    final b = _numbers(build);
    if (a == null || b == null) return live != build;
    for (var i = 0; i < 3; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  static List<int>? _numbers(String version) {
    final parts = version.split('.');
    if (parts.length < 3) return null;
    final numbers = <int>[];
    for (final part in parts.take(3)) {
      final digits = RegExp(r'^\d+').stringMatch(part);
      if (digits == null) return null;
      numbers.add(int.parse(digits));
    }
    return numbers;
  }

  static String _bare(String version) {
    final trimmed = version.trim();
    return trimmed.startsWith('v') ? trimmed.substring(1) : trimmed;
  }
}
