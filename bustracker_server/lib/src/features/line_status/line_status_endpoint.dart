import 'package:bustracker_server/src/features/limits/client_limits.dart';
import 'package:bustracker_server/src/features/limits/limits.dart';
import 'package:bustracker_server/src/features/network/ids.dart';
import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

import 'line_status_cache.dart';

/// The disruptions TfL reports in force now on bus lines.
///
/// Public, within each client's [Limits]; every call may throw
/// [RateLimitedException]. TfL's statuses are fetched only when asked for,
/// shared for five minutes and within the process's TfL budget
/// ([LineStatusCache]). Nothing is stored.
class LineStatusEndpoint extends Endpoint {
  /// The most line ids [disruptions] answers for.
  static const int maxLines = 30;

  /// The disruptions on [lineIds] (e.g. `73`, `N73`), at most 30 of them.
  ///
  /// Null when nothing is held and TfL cannot be reached.
  Future<LineStatuses?> disruptions(
    Session session,
    List<String> lineIds,
  ) async {
    ClientLimits.shared.admit(session);
    final lines = {
      for (final id in lineIds.take(maxLines))
        if (normaliseLineId(id) case final line when line.isNotEmpty) line,
    };
    return LineStatusCache.shared.disruptionsFor(session, lines);
  }
}
