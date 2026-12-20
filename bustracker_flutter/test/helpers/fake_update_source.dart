import 'package:bustracker_flutter/services/update_service.dart';

/// The web host's live version at the app's edge: [live] is what
/// `/version.json` says, or [error] is thrown while set, as a failed fetch.
/// Counts the checks and the page reloads.
class FakeUpdateSource implements UpdateSource {
  FakeUpdateSource({this.live});

  String? live;
  Object? error;

  int checks = 0;
  int reloads = 0;

  @override
  Future<String?> liveVersion() async {
    checks++;
    final failure = error;
    if (failure != null) throw failure;
    return live;
  }

  @override
  void reload() => reloads++;
}
