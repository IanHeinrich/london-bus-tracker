import 'dart:io' show Platform;

import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// Liveness, and nothing else.
///
/// Public like every endpoint, and answered without touching any limit or
/// table: the app calls it at boot to tell an unreachable server from a
/// broken one. It must never grow a field that depends on who is asking.
class StatusEndpoint extends Endpoint {
  /// The environment variable the image sets to the release tag, e.g.
  /// `v0.1.11`.
  static const String versionKey = 'BUSTRACKER_VERSION';

  /// The server build's version: [versionKey] as the image sets it, or
  /// `dev` when it is unset, as outside the release image. Read at run time
  /// because `dart build cli` takes no `--define`.
  static final String version = () {
    final tag = Platform.environment[versionKey]?.trim() ?? '';
    return tag.isEmpty ? 'dev' : tag;
  }();

  Future<ServerStatus> health(Session session) async {
    return ServerStatus(
      serverTime: DateTime.now().toUtc(),
      runMode: session.serverpod.runMode,
      version: version,
    );
  }
}
