import 'dart:convert';

import 'package:dealerconnect/core/db/app_database.dart' as database;
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/orders/data/order_mapper.dart';
import 'package:dealerconnect/features/orders/data/order_repository_impl.dart';
import 'package:dealerconnect/features/orders/domain/order.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedClock implements Clock {
  _FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}

/// Generates `id-0`, `id-1`, ... so each write is predictable in assertions.
class _SequenceIds {
  int _next = 0;

  String call() => 'id-${_next++}';
}

Future<void> _noDelay(Duration _) async {}

void main() {
  late database.AppDatabase db;

  final now = DateTime.utc(2026, 12, 20, 9);

  const emulsion = OrderLine(
    sku: 'DC-EXT-001',
    productName: 'MonsoonShield Exterior Emulsion 1L',
    quantity: 2,
    unitPricePaisa: 42000,
    lineTotalPaisa: 84000,
  );
  const putty = OrderLine(
    sku: 'DC-PUT-005',
    productName: 'SmoothFinish Wall Putty 5KG',
    quantity: 1,
    unitPricePaisa: 24000,
    lineTotalPaisa: 24000,
  );

  setUp(() {
    db = database.AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  OrderRepositoryImpl repository({String Function()? generateId}) {
    return OrderRepositoryImpl(
      dao: db.ordersDao,
      outboxDao: db.outboxDao,
      clock: _FixedClock(now),
      generateId: generateId ?? _SequenceIds().call,
    );
  }

  test(
    'placeOrder writes the order, its lines and one pending outbox entry',
    () async {
      final order = await repository().placeOrder(
        dealerId: '0000100024',
        lines: const [emulsion, putty],
      );

      expect(order.clientOrderId, 'id-0');
      expect(order.dealerId, '0000100024');
      expect(order.status, OrderStatus.pending);
      expect(order.totalPaisa, 108000);
      expect(order.createdAt, now);
      expect(order.updatedAt, now);
      expect(order.erpOrderNumber, isNull);
      expect(order.rejectionReason, isNull);
      expect(order.replacesOrderId, isNull);

      final orderRow = await db.select(db.orders).getSingle();
      expect(orderRow.id, order.clientOrderId);
      expect(orderRow.dealerId, '0000100024');
      expect(orderRow.status, 'pending');
      expect(orderRow.totalPaisa, 108000);
      expect(orderRow.erpOrderNumber, isNull);
      expect(orderRow.createdAt, now);
      expect(orderRow.updatedAt, now);

      final lineRows = await db.select(db.orderLines).get();
      expect(lineRows.map((line) => line.sku), ['DC-EXT-001', 'DC-PUT-005']);
      expect(
        lineRows.every((line) => line.orderId == order.clientOrderId),
        isTrue,
        reason: 'every line belongs to the new order',
      );
      expect(lineRows.map((line) => line.lineTotalPaisa), [84000, 24000]);

      final outboxRow = await db.select(db.outboxEntries).getSingle();
      expect(outboxRow.id, 'id-1');
      expect(outboxRow.entityType, EntityType.order);
      expect(outboxRow.entityId, order.clientOrderId);
      expect(outboxRow.status, OutboxStatus.pending);
      expect(outboxRow.attempts, 0);
      expect(outboxRow.lastError, isNull);
      expect(outboxRow.nextAttemptAt, isNull);
      expect(outboxRow.createdAt, now);
      expect(outboxRow.updatedAt, now);

      final payload = Map<String, Object?>.from(
        jsonDecode(outboxRow.payloadJson) as Map,
      );
      expect(payload['KUNNR'], '0000100024');
      expect(payload['ZZCLIENT_ID'], order.clientOrderId);
      final items = payload['to_Items'] as List<Object?>;
      expect(items, hasLength(2));
      expect(items.first, containsPair('MATNR', 'DC-EXT-001'));
      expect(items.first, containsPair('KWMENG', '2'));
      expect(items.first, containsPair('NETPR', '420.00'));
    },
  );

  test('the stored outbox payload is accepted by the ERP as-is', () async {
    final order = await repository().placeOrder(
      dealerId: '0000100024',
      lines: const [emulsion],
    );
    final outboxRow = await db.select(db.outboxEntries).getSingle();
    final payload = Map<String, Object?>.from(
      jsonDecode(outboxRow.payloadJson) as Map,
    );

    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    final erp = FakeErpApi(settings: () => settings, delay: _noDelay);
    final response = await erp.submitOrder(
      payload,
      idempotencyKey: order.clientOrderId,
    );

    expect(parseOrderResponse(response), isNotEmpty);
    expect(erp.orderCount, 1);
  });

  test('a failing outbox insert rolls the order and its lines back', () async {
    // A fixed id generator makes the outbox insert collide with this row.
    const fixedId = 'fixed-id';
    await db.outboxDao.insertEntry(
      database.OutboxEntriesCompanion.insert(
        id: fixedId,
        entityType: EntityType.order,
        entityId: 'already-queued',
        payloadJson: '{}',
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );

    await expectLater(
      repository(generateId: () => fixedId)
          .placeOrder(dealerId: '0000100024', lines: const [emulsion]),
      throwsA(isA<Exception>()),
    );

    expect(await db.select(db.orders).get(), isEmpty);
    expect(await db.select(db.orderLines).get(), isEmpty);
    final outboxRows = await db.select(db.outboxEntries).get();
    expect(outboxRows, hasLength(1));
    expect(outboxRows.single.id, fixedId);
    expect(outboxRows.single.entityId, 'already-queued');
  });

  test(
    'placeOrder rejects an empty cart and non-positive quantities',
    () async {
      final repo = repository();

      await expectLater(
        repo.placeOrder(dealerId: '0000100024', lines: const []),
        throwsArgumentError,
      );
      await expectLater(
        repo.placeOrder(
          dealerId: '0000100024',
          lines: const [
            OrderLine(
              sku: 'DC-EXT-001',
              productName: 'MonsoonShield Exterior Emulsion 1L',
              quantity: 0,
              unitPricePaisa: 42000,
              lineTotalPaisa: 0,
            ),
          ],
        ),
        throwsArgumentError,
      );

      expect(await db.select(db.orders).get(), isEmpty);
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    },
  );

  test(
    'watchAllOrders and watchOrder rebuild orders with their lines',
    () async {
      final repo = repository();
      final placed = await repo.placeOrder(
        dealerId: '0000100024',
        lines: const [emulsion, putty],
      );

      final all = await repo.watchAllOrders().first;
      expect(all, hasLength(1));
      expect(all.single.clientOrderId, placed.clientOrderId);
      expect(all.single.lines.map((line) => line.sku), [
        'DC-EXT-001',
        'DC-PUT-005',
      ]);
      expect(all.single.totalPaisa, 108000);

      final one = await repo.watchOrder(placed.clientOrderId).first;
      expect(one?.clientOrderId, placed.clientOrderId);
      expect(one?.lines, hasLength(2));
      expect(await repo.watchOrder('missing').first, isNull);
    },
  );
}
