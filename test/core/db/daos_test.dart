import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/db/enums.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('DealersDao', () {
    final now = DateTime.utc(2026, 12, 20);

    DealersCompanion dealer(String id, String name, String area) {
      return DealersCompanion.insert(
        id: id,
        name: name,
        area: Value(area),
        creditLimitPaisa: 100000,
        outstandingPaisa: 0,
        updatedAt: now,
      );
    }

    test('watchAll filters by a substring of name or area', () async {
      await db.dealersDao.upsertAll([
        dealer('D1', 'Rahman Paint House', 'Uttara'),
        dealer('D2', 'Bismillah Traders', 'Mirpur'),
        dealer('D3', 'Gulshan Colors', 'Gulshan'),
      ]);

      final all = await db.dealersDao.watchAll().first;
      expect(all.map((d) => d.id), ['D2', 'D3', 'D1']);

      final byName = await db.dealersDao.watchAll(query: 'rahman').first;
      expect(byName.map((d) => d.id), ['D1']);

      final byArea = await db.dealersDao.watchAll(query: 'mirpur').first;
      expect(byArea.map((d) => d.id), ['D2']);
    });

    test('upsertAll replaces an existing row with the same id', () async {
      await db.dealersDao.upsertAll([dealer('D1', 'Old Name', 'Uttara')]);
      await db.dealersDao.upsertAll([dealer('D1', 'New Name', 'Uttara')]);

      final rows = await db.dealersDao.watchAll().first;
      expect(rows, hasLength(1));
      expect(rows.single.name, 'New Name');
    });
  });

  group('OutboxDao', () {
    final base = DateTime.utc(2026, 12, 20, 10);

    OutboxEntriesCompanion entry({
      required String id,
      required OutboxStatus status,
      required DateTime createdAt,
      DateTime? nextAttemptAt,
    }) {
      return OutboxEntriesCompanion.insert(
        id: id,
        entityType: EntityType.order,
        entityId: 'order-$id',
        payloadJson: '{}',
        status: status,
        createdAt: createdAt,
        updatedAt: createdAt,
        nextAttemptAt: Value(nextAttemptAt),
      );
    }

    Future<void> seedMixedQueue() async {
      await db.outboxDao.insertEntry(
        entry(
          id: 'due-retry',
          status: OutboxStatus.retryableFailure,
          createdAt: base.add(const Duration(minutes: 2)),
          nextAttemptAt: base.subtract(const Duration(minutes: 1)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'pending',
          status: OutboxStatus.pending,
          createdAt: base.add(const Duration(minutes: 3)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'due-retry-no-date',
          status: OutboxStatus.retryableFailure,
          createdAt: base.add(const Duration(minutes: 1)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'future-retry',
          status: OutboxStatus.retryableFailure,
          createdAt: base,
          nextAttemptAt: base.add(const Duration(minutes: 5)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'synced',
          status: OutboxStatus.synced,
          createdAt: base.subtract(const Duration(minutes: 1)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'rejected',
          status: OutboxStatus.rejected,
          createdAt: base.subtract(const Duration(minutes: 2)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'syncing',
          status: OutboxStatus.syncing,
          createdAt: base.subtract(const Duration(minutes: 3)),
        ),
      );
    }

    test('dueEntries returns only due entries, oldest first', () async {
      await seedMixedQueue();

      final due = await db.outboxDao.dueEntries(base);

      expect(due.map((e) => e.id), [
        'due-retry-no-date',
        'due-retry',
        'pending',
      ]);
    });

    test('dueEntries keeps sub-second creation order', () async {
      // Orders placed within the same second must still sync in order.
      await db.outboxDao.insertEntry(
        entry(
          id: 'second',
          status: OutboxStatus.pending,
          createdAt: base.add(const Duration(milliseconds: 600)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'first',
          status: OutboxStatus.pending,
          createdAt: base.add(const Duration(milliseconds: 200)),
        ),
      );

      final due = await db.outboxDao.dueEntries(base);

      expect(due.map((e) => e.id), ['first', 'second']);
    });

    test('watchPendingCount skips synced and rejected entries', () async {
      await seedMixedQueue();

      expect(await db.outboxDao.watchPendingCount().first, 5);
    });

    test('resetStuckSyncing moves syncing entries back to pending', () async {
      await db.outboxDao.insertEntry(
        entry(
          id: 'stuck-1',
          status: OutboxStatus.syncing,
          createdAt: base,
        ),
      );
      await db.outboxDao.insertEntry(
        entry(
          id: 'stuck-2',
          status: OutboxStatus.syncing,
          createdAt: base.add(const Duration(seconds: 1)),
        ),
      );
      await db.outboxDao.insertEntry(
        entry(id: 'queued', status: OutboxStatus.pending, createdAt: base),
      );

      expect(await db.outboxDao.resetStuckSyncing(), 2);

      final rows = await db.select(db.outboxEntries).get();
      expect(rows.every((r) => r.status == OutboxStatus.pending), isTrue);

      final due = await db.outboxDao.dueEntries(base);
      expect(due, hasLength(3));
    });
  });
}
