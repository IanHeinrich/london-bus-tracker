import 'dart:async';

import 'package:bustracker_flutter/services/install_service_stub.dart'
    if (dart.library.js_interop) 'package:bustracker_flutter/services/install_service_web.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stacked/stacked.dart';

/// How the browser lets the rider install the web app.
enum InstallState {
  /// Not offered: not the web, already installed or running from the home
  /// screen, or a browser with no install route we know.
  unavailable,

  /// Chrome or Edge gave us its install prompt.
  promptable,

  /// Safari on an iPhone or iPad: Share, then Add to Home Screen.
  iosSafari,

  /// Chrome, Edge or Firefox on an iPhone or iPad: Share in the address bar
  /// or menu, then Add to Home Screen.
  iosOther,

  /// An Android browser without a prompt: its menu, then Add to Home screen
  /// or Install app.
  androidMenu,
}

/// The browser's install route at the app's edge, so that tests never touch
/// the browser.
abstract interface class InstallSource {
  /// How the app can be installed now.
  InstallState get state;

  /// Whether the browser has said the app was installed.
  bool get installed;

  /// Shows the browser's install prompt, if it gave one, and answers whether
  /// the rider accepted. The prompt is spent either way.
  Future<bool> prompt();

  /// Fires when [state] may have changed: a prompt arrived, or the app was
  /// installed.
  Stream<void> get changes;
}

/// Offers installing the web app: the browser's own prompt where it gives
/// one, or the steps to follow where it does not.
///
/// [start] reads when the rider last chose Not now, kept on the device
/// under [dismissedKey]; the card stays hidden for [quietPeriod] after. A
/// prompt the rider declines counts as Not now. An install, whether by the
/// prompt or from the browser's menu, is kept under [installedKey] and ends
/// the offer for good: a rider who later opens the site in a browser tab
/// has the app already.
class InstallService with ListenableServiceMixin {
  InstallService({
    InstallSource? source,
    Future<SharedPreferences> Function()? preferences,
    DateTime Function()? now,
  }) : _source = source ?? platformInstallSource(),
       _preferences = preferences ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  final InstallSource _source;
  final Future<SharedPreferences> Function() _preferences;
  final DateTime Function() _now;

  /// The device storage key holding when the rider last chose Not now.
  static const dismissedKey = 'install/dismissedAt';

  /// The device storage key holding that the rider installed the app.
  static const installedKey = 'install/installed';

  /// How long the card stays hidden after Not now.
  static const quietPeriod = Duration(days: 30);

  InstallState _state = InstallState.unavailable;
  DateTime? _dismissedAt;
  bool _installed = false;
  bool _started = false;
  bool _loaded = false;
  StreamSubscription<void>? _changes;

  InstallState get state => _state;

  /// Whether to offer installing: there is a route, the app is not
  /// installed, and the rider has not chosen Not now in the last
  /// [quietPeriod].
  bool get showCard {
    if (!_loaded || _installed || _state == InstallState.unavailable) {
      return false;
    }
    final dismissedAt = _dismissedAt;
    return dismissedAt == null || _now().difference(dismissedAt) >= quietPeriod;
  }

  /// Whether the app can be installed now, whatever the card: there is a
  /// route and the app is not installed. The menu offers it then.
  bool get canInstall =>
      _loaded && !_installed && _state != InstallState.unavailable;

  /// Reads the last Not now and what the browser offers. Once started,
  /// calls do nothing.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _changes = _source.changes.listen((_) => _refresh());
    final preferences = await _tryPreferences();
    _dismissedAt = _readDismissed(preferences);
    _installed = preferences?.getBool(installedKey) ?? false;
    _loaded = true;
    _refresh();
  }

  /// Shows the browser's install prompt.
  Future<void> install() async {
    if (_state != InstallState.promptable) return;
    final bool accepted;
    try {
      accepted = await _source.prompt();
    } on Object {
      _refresh();
      return;
    }
    if (!accepted) {
      await dismiss();
      return;
    }
    await _markInstalled();
  }

  /// The rider chose Not now: hides the card for [quietPeriod].
  Future<void> dismiss() async {
    final now = _now();
    _dismissedAt = now;
    _state = _stateNow;
    notifyListeners();
    try {
      await (await _preferences()).setString(
        dismissedKey,
        now.toUtc().toIso8601String(),
      );
    } on Object {
      // Hidden for this run only; the next start offers it again.
    }
  }

  /// Stops listening to the browser, for a service being thrown away.
  void dispose() {
    unawaited(_changes?.cancel());
    _changes = null;
  }

  InstallState get _stateNow =>
      _installed ? InstallState.unavailable : _source.state;

  void _refresh() {
    if (_source.installed && !_installed) {
      unawaited(_markInstalled());
      return;
    }
    _state = _stateNow;
    notifyListeners();
  }

  /// The app is installed: the offer ends now and on every later start.
  Future<void> _markInstalled() async {
    _installed = true;
    _state = InstallState.unavailable;
    notifyListeners();
    try {
      await (await _preferences()).setBool(installedKey, true);
    } on Object {
      // Not offered for this run only; the next start asks the browser.
    }
  }

  Future<SharedPreferences?> _tryPreferences() async {
    try {
      return await _preferences();
    } on Object {
      return null;
    }
  }

  DateTime? _readDismissed(SharedPreferences? preferences) {
    final stored = preferences?.getString(dismissedKey);
    return stored == null ? null : DateTime.tryParse(stored);
  }
}
