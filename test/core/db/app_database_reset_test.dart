import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 20);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.dealersDao.upsertAll([
      DealersCompanion.insert(
        id: 'D1',
        name: 'Rahman Paint House',
        creditLimitPaisa: 100000,
        outstandingPaisa: 0,
        updatedAt: now,
      ),
    ]);
    await db.productsDao.upsertAll([
      ProductsCompanion.insert(sku: 'SKU-1', name: 'Paint', pricePaisa: 100),
    ]);
    await db.ordersDao.insertOrder(
      OrdersCompanion.insert(
        id: 'O1',
        dealerId: 'D1',
        status: 'pending',
        totalPaisa: 100,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.ordersDao.insertLines([
      OrderLinesCompanion.insert(
        orderId: 'O1',
        sku: 'SKU-1',
        productName: 'Paint',
        quantity: 1,
        unitPricePaisa: 100,
        lineTotalPaisa: 100,
      ),
    ]);
    await db.visitsDao.insert(
      VisitsCompanion.insert(
        id: 'V1',
        dealerId: 'D1',
        checkedInAt: now,
        status: 'pending',
      ),
    );
    await db.paymentsDao.insert(
      PaymentsCompanion.insert(
        id: 'P1',
        dealerId: 'D1',
        amountPaisa: 100,
        method: 'cash',
        status: 'pending',
        createdAt: now,
      ),
    );
    await db.outboxDao.insertEntry(
      OutboxEntriesCompanion.insert(
        id: 'OB1',
        entityType: EntityType.order,
        entityId: 'O1',
        payloadJson: '{}',
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.syncMetaDao.writeValue(
      DebugSettings.storageKey,
      '{"networkOnline":false}',
    );
    await db.syncMetaDao.writeValue('last_synced_at', now.toIso8601String());
  });

  tearDown(() async {
    await db.close();
  });

  test('resetDemoData clears business rows but keeps debug settings', () async {
    await db.resetDemoData(keepSyncMetaKey: DebugSettings.storageKey);

    expect(await db.select(db.orders).get(), isEmpty);
    expect(await db.select(db.orderLines).get(), isEmpty);
    expect(await db.select(db.visits).get(), isEmpty);
    expect(await db.select(db.payments).get(), isEmpty);
    expect(await db.select(db.outboxEntries).get(), isEmpty);
    expect(await db.select(db.dealers).get(), isEmpty);
    expect(await db.select(db.products).get(), isEmpty);

    final meta = await db.select(db.syncMeta).get();
    expect(meta.map((row) => row.key), [DebugSettings.storageKey]);
    expect(meta.single.value, '{"networkOnline":false}');
  });

  test('resetDemoData can wipe every sync_meta row', () async {
    await db.resetDemoData(keepSyncMetaKey: '');

    expect(await db.select(db.syncMeta).get(), isEmpty);
  });
}
