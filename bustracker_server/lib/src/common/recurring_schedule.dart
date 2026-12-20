import 'package:bustracker_server/src/generated/future_calls.dart';
import 'package:serverpod/protocol.dart' show FutureCallEntry;
import 'package:serverpod/serverpod.dart';

/// Makes sure exactly one recurring future call is stored under
/// [identifier], on [cron], calling [schedule] to write it when it is not.
///
/// An existing schedule with the right cron is left alone; anything else
/// (none, a different cron, or a duplicate a crash mid-run can leave) is
/// replaced. The check and the write are not atomic, which is safe because
/// production runs one instance.
Future<void> ensureRecurringSchedule(
  Serverpod pod, {
  required String identifier,
  required String cron,
  required Future<void> Function() schedule,
}) async {
  final session = await pod.createSession(enableLogging: false);
  try {
    final entries = await FutureCallEntry.db.find(
      session,
      where: (t) => t.identifier.equals(identifier),
    );
    final scheduled =
        entries.length == 1 &&
        switch (entries.single.scheduling) {
          CronFutureCallScheduling(cron: final stored) => stored == cron,
          _ => false,
        };
    if (!scheduled) {
      await pod.futureCalls.cancel(identifier);
      await schedule();
    }
  } finally {
    await session.close();
  }
}
