import 'dart:async';
import 'dart:math';

import 'package:dealerconnect/core/db/app_database.dart' as appdb;
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/erp_api.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/core/sync/backoff.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/dealers/data/dealer_repository_impl.dart';
import 'package:dealerconnect/features/orders/data/order_repository_impl.dart';
import 'package:dealerconnect/features/orders/domain/order.dart';
import 'package:dealerconnect/features/products/data/product_repository_impl.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _noDelay(Duration _) async {}

class _FakeClock implements Clock {
  _FakeClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration duration) => _now = _now.add(duration);
}

/// Delegates to a real [FakeErpApi] while recording order submissions.
class _SpyErpApi implements ErpApi {
  _SpyErpApi(this.inner);

  final ErpApi inner;
  final List<String> submittedOrderKeys = <String>[];
  final List<String> submittedVisitKeys = <String>[];
  final List<String> submittedPaymentKeys = <String>[];
  int fetchDealersCalls = 0;
  int fetchProductsCalls = 0;

  @override
  Future<Map<String, Object?>> fetchDealers() {
    fetchDealersCalls++;
    return inner.fetchDealers();
  }

  @override
  Future<Map<String, Object?>> fetchProducts() {
    fetchProductsCalls++;
    return inner.fetchProducts();
  }

  @override
  Future<Map<String, Object?>> submitOrder(
    Map<String, Object?> orderDto, {
    required String idempotencyKey,
  }) {
    submittedOrderKeys.add(idempotencyKey);
    return inner.submitOrder(orderDto, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Map<String, Object?>> submitVisit(
    Map<String, Object?> visitDto, {
    required String idempotencyKey,
  }) {
    submittedVisitKeys.add(idempotencyKey);
    return inner.submitVisit(visitDto, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Map<String, Object?>> submitPayment(
    Map<String, Object?> paymentDto, {
    required String idempotencyKey,
  }) {
    submittedPaymentKeys.add(idempotencyKey);
    return inner.submitPayment(paymentDto, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Map<String, Object?>> login(String username, String password) {
    return inner.login(username, password);
  }

  @override
  Future<Map<String, Object?>> refreshToken(String refreshToken) {
    return inner.refreshToken(refreshToken);
  }
}

/// Random returning the lowest or highest possible value, for exact bounds.
class _FixedRandom implements Random {
  const _FixedRandom(this.high);

  final bool high;

  @override
  bool nextBool() => high;

  @override
  double nextDouble() => high ? 1 : 0;

  @override
  int nextInt(int max) => high ? max - 1 : 0;
}

const _emulsionLine = OrderLine(
  sku: 'DC-EXT-001',
  productName: 'MonsoonShield Exterior Emulsion 1L',
  quantity: 2,
  unitPricePaisa: 42000,
  lineTotalPaisa: 84000,
);

const _bigLine = OrderLine(
  sku: 'DC-EXT-004',
  productName: 'MonsoonShield Exterior Emulsion 4L',
  quantity: 10,
  unitPricePaisa: 158000,
  lineTotalPaisa: 1580000,
);

const _singleLargeLine = OrderLine(
  sku: 'DC-EXT-004',
  productName: 'MonsoonShield Exterior Emulsion 4L',
  quantity: 1,
  unitPricePaisa: 158000,
  lineTotalPaisa: 158000,
);

void main() {
  late appdb.AppDatabase db;
  late _FakeClock clock;
  late DebugSettings settings;
  late FakeErpApi api;
  late _SpyErpApi spy;
  late OrderRepositoryImpl orders;
  late int pullCalls;

  final start = DateTime.utc(2026, 12, 20, 9);
  final minRandom = const _FixedRandom(false);
  final maxRandom = const _FixedRandom(true);

  setUp(() {
    db = appdb.AppDatabase.forTesting(NativeDatabase.memory());
    clock = _FakeClock(start);
    settings = const DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    api = FakeErpApi(
      settings: () => settings,
      random: Random(42),
      delay: _noDelay,
    );
    spy = _SpyErpApi(api);
    pullCalls = 0;
    orders = OrderRepositoryImpl(
      dao: db.ordersDao,
      outboxDao: db.outboxDao,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  SyncEngine engine({ErpApi? erp, Future<void> Function()? pull}) {
    return SyncEngine(
      db: db,
      erpApi: erp ?? spy,
      clock: clock,
      random: Random(7),
      pull: pull ?? () async => pullCalls++,
    );
  }

  Future<appdb.OutboxEntry> outboxRowFor(String orderId) async {
    final rows = await db.select(db.outboxEntries).get();
    return rows.singleWhere((row) => row.entityId == orderId);
  }

  Future<appdb.Order> orderRowFor(String orderId) async {
    return (db.select(
      db.orders,
    )..where((t) => t.id.equals(orderId))).getSingle();
  }

  test('order created offline stays pending then syncs to synced with VBELN '
      'once online', () async {
    settings = settings.copyWith(networkOnline: false);
    final order = await orders.placeOrder(
      dealerId: '0000100024',
      lines: const [_emulsionLine],
    );

    // Nothing has been attempted yet: order and outbox are still pending.
    var orderRow = await orderRowFor(order.clientOrderId);
    var outboxRow = await outboxRowFor(order.clientOrderId);
    expect(orderRow.status, 'pending');
    expect(orderRow.erpOrderNumber, isNull);
    expect(outboxRow.status, OutboxStatus.pending);
    expect(outboxRow.attempts, 0);
    expect(spy.submittedOrderKeys, isEmpty);

    settings = settings.copyWith(networkOnline: true);
    final report = await engine().syncNow();

    expect(report.pushed, 1);
    expect(report.failed, 0);
    expect(report.rejected, 0);
    expect(report.pulled, isTrue);
    expect(report.error, isNull);

    orderRow = await orderRowFor(order.clientOrderId);
    outboxRow = await outboxRowFor(order.clientOrderId);
    expect(orderRow.status, 'synced');
    expect(orderRow.erpOrderNumber, '0080000001');
    expect(outboxRow.status, OutboxStatus.synced);
    expect(outboxRow.lastError, isNull);
    expect(api.orderCount, 1);
    expect(await db.syncMetaDao.lastSyncedAt(), clock.now());
  });

  test('timeout after commit leaves retryableFailure, then retries to the same '
      'VBELN with exactly one ERP order', () async {
    settings = settings.copyWith(timeoutAfterCommit: true);
    final order = await orders.placeOrder(
      dealerId: '0000100024',
      lines: const [_singleLargeLine],
    );

    final first = await engine().syncNow();

    expect(first.pushed, 0);
    expect(first.failed, 1);
    expect(first.error, isA<ApiTimeoutException>());
    expect(api.orderCount, 1, reason: 'the fake committed before timing out');

    var orderRow = await orderRowFor(order.clientOrderId);
    var outboxRow = await outboxRowFor(order.clientOrderId);
    expect(orderRow.status, 'retrying');
    expect(orderRow.erpOrderNumber, isNull);
    expect(outboxRow.status, OutboxStatus.retryableFailure);
    expect(outboxRow.attempts, 1);
    expect(outboxRow.nextAttemptAt, isNotNull);

    settings = settings.copyWith(timeoutAfterCommit: false);
    clock.advance(const Duration(minutes: 6));
    final second = await engine().syncNow();

    expect(second.pushed, 1);
    expect(second.failed, 0);
    orderRow = await orderRowFor(order.clientOrderId);
    outboxRow = await outboxRowFor(order.clientOrderId);
    expect(orderRow.status, 'synced');
    expect(orderRow.erpOrderNumber, '0080000001');
    expect(outboxRow.status, OutboxStatus.synced);
    expect(api.orderCount, 1);
    expect(spy.submittedOrderKeys, [order.clientOrderId, order.clientOrderId]);
  });

  test(
    'credit-limit rejection marks the order rejected and is not retried',
    () async {
      // Dealer 0000100023 has only ৳12,500 available; this order is ৳15,800.
      final order = await orders.placeOrder(
        dealerId: '0000100023',
        lines: const [_bigLine],
      );

      final report = await engine().syncNow();

      expect(report.rejected, 1);
      expect(report.pushed, 0);
      expect(report.failed, 0);
      final outboxRow = await outboxRowFor(order.clientOrderId);
      final orderRow = await orderRowFor(order.clientOrderId);
      expect(outboxRow.status, OutboxStatus.rejected);
      expect(outboxRow.lastError, contains('credit limit'));
      expect(orderRow.status, 'rejected');
      expect(orderRow.rejectionReason, outboxRow.lastError);
      expect(orderRow.erpOrderNumber, isNull);
      expect(spy.submittedOrderKeys, [order.clientOrderId]);
      expect(api.orderCount, 0);

      clock.advance(const Duration(hours: 1));
      final second = await engine().syncNow();

      expect(second.rejected, 0);
      expect(second.pushed, 0);
      expect(spy.submittedOrderKeys, [order.clientOrderId]);
      expect(
        (await outboxRowFor(order.clientOrderId)).status,
        OutboxStatus.rejected,
      );
    },
  );

  test(
    'network failure increments attempts and backs off using the fake clock',
    () async {
      settings = settings.copyWith(networkOnline: false);
      final order = await orders.placeOrder(
        dealerId: '0000100024',
        lines: const [_emulsionLine],
      );

      final first = await engine().syncNow();

      expect(first.failed, 1);
      expect(first.pulled, isFalse);
      expect(first.error, isA<NetworkException>());
      expect(pullCalls, 0);
      final firstRow = await outboxRowFor(order.clientOrderId);
      expect(firstRow.status, OutboxStatus.retryableFailure);
      expect(firstRow.attempts, 1);
      expect(firstRow.lastError, isNotEmpty);
      final firstNextAttempt = firstRow.nextAttemptAt!;
      final firstDelay = firstNextAttempt.difference(clock.now());
      expect(
        firstDelay.inMilliseconds,
        inInclusiveRange(2500, 5000),
        reason: 'attempt 1 uses 5 s raw delay with 50%..100% jitter',
      );
      expect((await orderRowFor(order.clientOrderId)).status, 'retrying');

      // Before nextAttemptAt the entry is not due, so no API call is made.
      clock.advance(const Duration(seconds: 2));
      final early = await engine().syncNow();
      expect(early.failed, 0);
      expect(early.pushed, 0);
      expect(spy.submittedOrderKeys, hasLength(1));
      expect((await outboxRowFor(order.clientOrderId)).attempts, 1);

      // Past nextAttemptAt the second failure raises attempts and the delay.
      clock.advance(const Duration(minutes: 6));
      final second = await engine().syncNow();
      expect(second.failed, 1);
      expect(spy.submittedOrderKeys, hasLength(2));
      final secondRow = await outboxRowFor(order.clientOrderId);
      expect(secondRow.status, OutboxStatus.retryableFailure);
      expect(secondRow.attempts, 2);
      final secondDelay = secondRow.nextAttemptAt!.difference(clock.now());
      expect(
        secondDelay.inMilliseconds,
        inInclusiveRange(5000, 10000),
        reason: 'attempt 2 uses 10 s raw delay with 50%..100% jitter',
      );
      expect(secondDelay, greaterThan(firstDelay));

      // Bounds also match the shared backoff function's range.
      expect(
        firstDelay.inMilliseconds,
        inInclusiveRange(
          backoffDelay(1, random: minRandom).inMilliseconds,
          backoffDelay(1, random: maxRandom).inMilliseconds,
        ),
      );
    },
  );

  test('two concurrent syncNow calls share one run and submit once', () async {
    final gate = Completer<void>();
    final started = Completer<void>();
    final gatedApi = FakeErpApi(
      settings: () => settings,
      random: Random(42),
      delay: (duration) async {
        if (!started.isCompleted) {
          started.complete();
        }
        await gate.future;
      },
    );
    final gatedSpy = _SpyErpApi(gatedApi);
    final order = await orders.placeOrder(
      dealerId: '0000100024',
      lines: const [_emulsionLine],
    );
    final sync = engine(erp: gatedSpy, pull: () async {});

    final first = sync.syncNow();
    await started.future;
    final second = sync.syncNow();

    expect(identical(first, second), isTrue);
    gate.complete();
    final reports = await Future.wait([first, second]);

    expect(reports[0].pushed, 1);
    expect(reports[1].pushed, 1);
    expect(gatedSpy.submittedOrderKeys, [order.clientOrderId]);
    expect(gatedApi.orderCount, 1);
  });

  test('recoverOnStartup resets stuck syncing outbox and order rows', () async {
    final order = await orders.placeOrder(
      dealerId: '0000100024',
      lines: const [_emulsionLine],
    );
    final entry = await outboxRowFor(order.clientOrderId);
    await db.outboxDao.updateEntry(
      entry.id,
      appdb.OutboxEntriesCompanion(
        status: const Value(OutboxStatus.syncing),
        updatedAt: Value(clock.now()),
      ),
    );
    await (db.update(db.orders)..where((t) => t.id.equals(order.clientOrderId)))
        .write(const appdb.OrdersCompanion(status: Value('syncing')));

    final sync = engine();
    await sync.recoverOnStartup();

    expect(
      (await outboxRowFor(order.clientOrderId)).status,
      OutboxStatus.pending,
    );
    expect((await orderRowFor(order.clientOrderId)).status, 'pending');

    // The recovered entry is due again and syncs normally.
    final report = await sync.syncNow();
    expect(report.pushed, 1);
    expect((await orderRowFor(order.clientOrderId)).status, 'synced');
  });

  test('entries are pushed oldest-first in creation order', () async {
    final placed = <Order>[];
    for (var i = 0; i < 3; i++) {
      placed.add(
        await orders.placeOrder(
          dealerId: '0000100024',
          lines: const [_emulsionLine],
        ),
      );
      clock.advance(const Duration(seconds: 1));
    }

    final report = await engine().syncNow();

    expect(report.pushed, 3);
    expect(spy.submittedOrderKeys, [
      placed[0].clientOrderId,
      placed[1].clientOrderId,
      placed[2].clientOrderId,
    ]);
    expect(
      (await orderRowFor(placed[0].clientOrderId)).erpOrderNumber,
      '0080000001',
    );
    expect(
      (await orderRowFor(placed[1].clientOrderId)).erpOrderNumber,
      '0080000002',
    );
    expect(
      (await orderRowFor(placed[2].clientOrderId)).erpOrderNumber,
      '0080000003',
    );
  });

  test(
    'order and outbox entry are written atomically (collision rolls back)',
    () async {
      // The order repository test covers this too; kept here as the Phase 3.8
      // sync-engine reference check.
      const collisionId = 'colliding-id';
      await db.outboxDao.insertEntry(
        appdb.OutboxEntriesCompanion.insert(
          id: collisionId,
          entityType: EntityType.order,
          entityId: 'already-queued',
          payloadJson: '{}',
          status: OutboxStatus.pending,
          createdAt: clock.now(),
          updatedAt: clock.now(),
        ),
      );
      final collidingRepo = OrderRepositoryImpl(
        dao: db.ordersDao,
        outboxDao: db.outboxDao,
        clock: clock,
        generateId: () => collisionId,
      );

      await expectLater(
        collidingRepo.placeOrder(
          dealerId: '0000100024',
          lines: const [_emulsionLine],
        ),
        throwsA(isA<Exception>()),
      );

      expect(await db.select(db.orders).get(), isEmpty);
      expect(await db.select(db.orderLines).get(), isEmpty);
      final outboxRows = await db.select(db.outboxEntries).get();
      expect(outboxRows, hasLength(1));
      expect(outboxRows.single.entityId, 'already-queued');
    },
  );

  test(
    'pull runs after push so a synced order updates the local dealer balance',
    () async {
      final dealerRepo = DealerRepositoryImpl(
        dao: db.dealersDao,
        erpApi: api,
        clock: clock,
      );
      final productRepo = ProductRepositoryImpl(
        dao: db.productsDao,
        erpApi: api,
      );
      final order = await orders.placeOrder(
        dealerId: '0000100024',
        lines: const [_singleLargeLine],
      );
      expect(order.totalPaisa, 158000);

      final report = await engine(
        pull: () async {
          pullCalls++;
          await dealerRepo.pullFromErp();
          await productRepo.pullFromErp();
        },
      ).syncNow();

      expect(report.pushed, 1);
      expect(report.pulled, isTrue);
      expect(report.error, isNull);
      expect(pullCalls, 1);
      expect((await orderRowFor(order.clientOrderId)).status, 'synced');

      // Local dealer balance includes the just-synced order (was ৳2,10,000).
      final dealerRow = await (db.select(
        db.dealers,
      )..where((t) => t.id.equals('0000100024'))).getSingle();
      expect(dealerRow.outstandingPaisa, 21000000 + 158000);
      expect(dealerRow.name, seedDealers[1]['NAME1']);
      expect(await db.select(db.products).get(), isNotEmpty);
      expect(await db.syncMetaDao.lastSyncedAt(), clock.now());
    },
  );

  test('a corrupt outbox payload is rejected, never retried', () async {
    await db.outboxDao.insertEntry(
      appdb.OutboxEntriesCompanion.insert(
        id: 'corrupt',
        entityType: EntityType.order,
        entityId: 'order-corrupt',
        payloadJson: '{not json',
        status: OutboxStatus.pending,
        createdAt: start,
        updatedAt: start,
      ),
    );

    final report = await engine().syncNow();
    await engine().syncNow();

    expect(report.rejected, 1);
    expect(spy.submittedOrderKeys, isEmpty);
    final row = await outboxRowFor('order-corrupt');
    expect(row.status, OutboxStatus.rejected);
    expect(row.lastError, contains('Corrupt outbox payload'));
  });

  test('a malformed pull is reported, not thrown, after a good push', () async {
    final order = await orders.placeOrder(
      dealerId: '0000100024',
      lines: const [_emulsionLine],
    );

    final report = await engine(
      pull: () async => throw const FormatException('bad envelope'),
    ).syncNow();

    expect(report.pushed, 1);
    expect(report.pulled, isFalse);
    expect(report.error, isA<FormatException>());
    expect((await orderRowFor(order.clientOrderId)).status, 'synced');
    expect(await db.syncMetaDao.lastSyncedAt(), isNull);
  });
}
