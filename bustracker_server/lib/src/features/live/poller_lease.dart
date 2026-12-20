import 'package:bustracker_server/src/generated/protocol.dart';
import 'package:serverpod/serverpod.dart';

/// A lease row in `live_poller_lease` that keeps a feed polled by one
/// instance at a time.
///
/// A guard against two instances polling at once, not high availability:
/// the vehicle store is per process, and a second instance would hold its
/// own, fed only while it held the lease, so production runs one.
///
/// A row rather than a Postgres advisory lock: a session-level advisory
/// lock belongs to one connection, and Serverpod hands out pooled
/// connections per query, so the lock would be taken and released on
/// whichever connection a query happened to get. Holding a dedicated
/// connection would mean opening one outside Serverpod. The row instead
/// works through the ORM, inside the test rollback, and lapses by itself if
/// the holder dies.
class PollerLease {
  PollerLease({
    required this.name,
    required this.holder,
    required this.duration,
    required DateTime Function() clock,
  }) : _clock = clock;

  /// What is being polled; one row per name.
  final String name;

  /// This instance's identity.
  final String holder;

  /// How long one acquisition lasts. Renewed on each poll, so it must be
  /// longer than the poll interval.
  final Duration duration;

  final DateTime Function() _clock;

  /// Takes or renews the lease. False while another holder's lease has not
  /// expired.
  Future<bool> tryAcquire(Session session) async {
    final now = _clock();
    final expiresAt = now.add(duration);
    try {
      return await session.db.transaction((transaction) async {
        final row = await LivePollerLease.db.findFirstRow(
          session,
          where: (t) => t.name.equals(name),
          transaction: transaction,
          lockMode: LockMode.forUpdate,
        );
        if (row == null) {
          await LivePollerLease.db.insertRow(
            session,
            LivePollerLease(name: name, holder: holder, expiresAt: expiresAt),
            transaction: transaction,
          );
          return true;
        }
        if (row.holder != holder && row.expiresAt.isAfter(now)) return false;
        await LivePollerLease.db.updateRow(
          session,
          row.copyWith(holder: holder, expiresAt: expiresAt),
          transaction: transaction,
        );
        return true;
      });
    } on DatabaseUniqueViolationException {
      // Another instance inserted the first row at the same moment.
      return false;
    }
  }

  /// Gives the lease up if this instance holds it, so another can take it
  /// at once rather than waiting for it to expire.
  Future<void> release(Session session) async {
    await LivePollerLease.db.deleteWhere(
      session,
      where: (t) => t.name.equals(name) & t.holder.equals(holder),
    );
  }
}
