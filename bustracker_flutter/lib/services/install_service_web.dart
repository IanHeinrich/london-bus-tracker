import 'dart:async';
import 'dart:js_interop';

import 'package:bustracker_flutter/services/install_service.dart';
import 'package:web/web.dart' as web;

/// The browser's install route, from what web/install.js kept and the
/// browser says about itself.
InstallSource platformInstallSource() => BrowserInstallSource();

/// [InstallSource] over the page's `window.busTrackerInstall`, which
/// web/install.js fills before Flutter starts, and the user agent.
class BrowserInstallSource implements InstallSource {
  BrowserInstallSource() {
    web.window.addEventListener('bustracker-install-ready', _onChange.toJS);
    web.window.addEventListener('bustracker-installed', _onChange.toJS);
  }

  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  @override
  bool get installed => _kept?.installed ?? false;

  @override
  InstallState get state {
    if (installed) return InstallState.unavailable;
    if (_runsInstalled) return InstallState.unavailable;
    if (_kept?.prompt != null) return InstallState.promptable;
    final navigator = web.window.navigator;
    return installRoute(navigator.userAgent, navigator.maxTouchPoints);
  }

  @override
  Future<bool> prompt() async {
    final kept = _kept;
    final event = kept?.prompt;
    if (kept == null || event == null) return false;
    kept.prompt = null;
    await event.prompt().toDart;
    final choice = await event.userChoice.toDart;
    return choice.outcome == 'accepted';
  }

  void _onChange(web.Event _) => _changes.add(null);

  /// Opened from the home screen or as an installed app.
  static bool get _runsInstalled {
    if (web.window.matchMedia('(display-mode: standalone)').matches) {
      return true;
    }
    return _AppleNavigator._(web.window.navigator).standalone ?? false;
  }
}

/// How a browser with no install prompt can install the app, from its
/// [userAgent] and [maxTouchPoints].
///
/// iPadOS Safari says it is a Mac, so a Mac with a touch screen is an iPad.
/// In-app browsers cannot add to the home screen.
InstallState installRoute(String userAgent, int maxTouchPoints) {
  final ipadAsMac = userAgent.contains('Macintosh') && maxTouchPoints > 1;
  final ios = _iosDevice.hasMatch(userAgent) || ipadAsMac;
  if (_inApp.hasMatch(userAgent)) return InstallState.unavailable;
  if (ios) {
    if (_iosOtherBrowser.hasMatch(userAgent)) return InstallState.iosOther;
    if (!userAgent.contains('Safari/')) return InstallState.unavailable;
    return InstallState.iosSafari;
  }
  if (userAgent.contains('Android')) {
    if (userAgent.contains('; wv)')) return InstallState.unavailable;
    return InstallState.androidMenu;
  }
  return InstallState.unavailable;
}

final _iosDevice = RegExp('iPhone|iPad|iPod');
final _iosOtherBrowser = RegExp('CriOS|FxiOS|EdgiOS');
final _inApp = RegExp(
  'FBAN|FBAV|Instagram|LinkedInApp|Twitter|MicroMessenger|Snapchat|'
  r'GSA/|Line/',
);

@JS('busTrackerInstall')
external _KeptInstall? get _kept;

extension type _KeptInstall._(JSObject _) implements JSObject {
  external _InstallPromptEvent? get prompt;
  external set prompt(_InstallPromptEvent? value);
  external bool? get installed;
}

extension type _InstallPromptEvent._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
  external JSPromise<_InstallChoice> get userChoice;
}

extension type _InstallChoice._(JSObject _) implements JSObject {
  external String get outcome;
}

extension type _AppleNavigator._(JSObject _) implements JSObject {
  external bool? get standalone;
}
