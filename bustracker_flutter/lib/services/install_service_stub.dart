import 'package:bustracker_flutter/services/install_service.dart';

/// Off the web there is nothing to install: the app is already one.
InstallSource platformInstallSource() => const _NoInstallSource();

class _NoInstallSource implements InstallSource {
  const _NoInstallSource();

  @override
  InstallState get state => InstallState.unavailable;

  @override
  bool get installed => false;

  @override
  Future<bool> prompt() async => false;

  @override
  Stream<void> get changes => const Stream.empty();
}
