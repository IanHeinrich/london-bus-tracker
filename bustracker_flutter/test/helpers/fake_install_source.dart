import 'dart:async';

import 'package:bustracker_flutter/services/install_service.dart';

/// The browser's install route at the app's edge.
///
/// [state] is what the browser offers; [offer] changes it as the browser's
/// events do, and [install] says the app was installed from the browser's
/// own menu. The prompt answers [accept] and leaves [state] at
/// [afterPrompt], as a spent prompt is gone. Defaults to nothing to
/// install, as off the web.
class FakeInstallSource implements InstallSource {
  FakeInstallSource({
    this.state = InstallState.unavailable,
    this.accept = true,
    this.afterPrompt = InstallState.unavailable,
  });

  @override
  InstallState state;

  @override
  bool installed = false;

  bool accept;
  InstallState afterPrompt;

  /// How many times the app showed the browser's prompt.
  int prompts = 0;

  final _changes = StreamController<void>.broadcast();

  /// The browser now offers [to], and says so.
  void offer(InstallState to) {
    state = to;
    _changes.add(null);
  }

  /// The app was installed, and the browser says so.
  void install() {
    installed = true;
    state = InstallState.unavailable;
    _changes.add(null);
  }

  @override
  Future<bool> prompt() async {
    prompts++;
    state = afterPrompt;
    return accept;
  }

  @override
  Stream<void> get changes => _changes.stream;
}
