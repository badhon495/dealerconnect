import 'package:drift/drift.dart';

import '../app_database.dart';
import '../enums.dart';
import '../tables.dart';

part 'outbox_dao.g.dart';

/// Access to the outbox queue that powers offline sync.
@DriftAccessor(tables: [OutboxEntries])
class OutboxDao extends DatabaseAccessor<AppDatabase> with _$OutboxDaoMixin {
  OutboxDao(super.db);

  /// Counts entries that still need work (anything not synced or rejected).
  ///
  /// Drives the sync badge in the app bar.
  Stream<int> watchPendingCount() {
    final count = countAll();
    return _pendingCountQuery(count)
        .map((row) => row.read(count) ?? 0)
        .watchSingle();
  }

  /// One-shot count of entries that still need work.
  ///
  /// Used right after a sync to word the SnackBar summary ("3 waiting")
  /// without subscribing to a stream.
  Future<int> pendingCount() async {
    final count = countAll();
    final row = await _pendingCountQuery(count).getSingle();
    return row.read(count) ?? 0;
  }

  Selectable<TypedResult> _pendingCountQuery(Expression<int> count) {
    return selectOnly(outboxEntries)
      ..addColumns([count])
      ..where(
        outboxEntries.status.isNotInValues([
          OutboxStatus.synced,
          OutboxStatus.rejected,
        ]),
      );
  }

  /// Entries the sync engine may push at [now], oldest first.
  ///
  /// A retryable failure is only due once its backoff timestamp has passed;
  /// pending entries are always due.
  Future<List<OutboxEntry>> dueEntries(DateTime now) {
    return (select(outboxEntries)
          ..where(
            (t) =>
                t.status.equalsValue(OutboxStatus.pending) |
                (t.status.equalsValue(OutboxStatus.retryableFailure) &
                    (t.nextAttemptAt.isNull() |
                        t.nextAttemptAt.isSmallerOrEqualValue(now))),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// Moves rows stuck in `syncing` (app killed mid-push) back to `pending`.
  ///
  /// Called once at startup so no entry is lost to a crash.
  Future<int> resetStuckSyncing() {
    return (update(
      outboxEntries,
    )..where((t) => t.status.equalsValue(OutboxStatus.syncing))).write(
      const OutboxEntriesCompanion(status: Value(OutboxStatus.pending)),
    );
  }

  /// Adds a new entry to the queue.
  Future<void> insertEntry(OutboxEntriesCompanion entry) async {
    await into(outboxEntries).insert(entry);
  }

  /// Applies [changes] to the entry with [id]; returns the number of rows.
  Future<int> updateEntry(String id, OutboxEntriesCompanion changes) {
    return (update(
      outboxEntries,
    )..where((t) => t.id.equals(id))).write(changes);
  }
}
