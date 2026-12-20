import 'package:bustracker_flutter/services/update_service.dart';

/// Off the web a release comes through the store: nothing to ask.
UpdateSource platformUpdateSource() => const _NoUpdateSource();

class _NoUpdateSource implements UpdateSource {
  const _NoUpdateSource();

  @override
  Future<String?> liveVersion() async => null;

  @override
  void reload() {}
}
