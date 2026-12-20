import 'dart:convert';
import 'dart:math';

import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/erp_api.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime.utc(2026, 12, 21, 9);
}

/// ERP whose every submit throws [error] (or returns [response]); counts calls.
class _ScriptedErp implements ErpApi {
  _ScriptedErp({this.error, this.response = const {}});

  final Object? error;
  final Map<String, Object?> response;
  int submits = 0;

  Future<Map<String, Object?>> _submit() async {
    submits++;
    if (error != null) throw error!;
    return response;
  }

  @override
  Future<Map<String, Object?>> submitOrder(
    Map<String, Object?> orderDto, {
    required String idempotencyKey,
  }) => _submit();

  @override
  Future<Map<String, Object?>> submitVisit(
    Map<String, Object?> visitDto, {
    required String idempotencyKey,
  }) => _submit();

  @override
  Future<Map<String, Object?>> submitPayment(
    Map<String, Object?> paymentDto, {
    required String idempotencyKey,
  }) => _submit();

  @override
  Future<Map<String, Object?>> fetchDealers() async => const {};

  @override
  Future<Map<String, Object?>> fetchProducts() async => const {};

  @override
  Future<Map<String, Object?>> login(String username, String password) =>
      throw UnimplementedError();

  @override
  Future<Map<String, Object?>> refreshToken(String refreshToken) =>
      throw UnimplementedError();
}

void main() {
  late AppDatabase db;
  final now = _FixedClock().now();

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<void> queue(String id, EntityType type, int minute) async {
    final at = now.subtract(Duration(minutes: 10 - minute));
    switch (type) {
      case EntityType.order:
        await db.ordersDao.insertOrder(
          OrdersCompanion.insert(
            id: id,
            dealerId: 'D1',
            status: 'pending',
            totalPaisa: 100,
            createdAt: at,
            updatedAt: at,
          ),
        );
      case EntityType.visit:
        await db.visitsDao.insert(
          VisitsCompanion.insert(
            id: id,
            dealerId: 'D1',
            checkedInAt: at,
            status: 'pending',
          ),
        );
      case EntityType.payment:
        await db.paymentsDao.insert(
          PaymentsCompanion.insert(
            id: id,
            dealerId: 'D1',
            amountPaisa: 100,
            method: 'mobile_wallet',
            status: 'pending',
            createdAt: at,
          ),
        );
    }
    await db.outboxDao.insertEntry(
      OutboxEntriesCompanion.insert(
        id: 'outbox-$id',
        entityType: type,
        entityId: id,
        payloadJson: jsonEncode({'KUNNR': 'D1'}),
        status: OutboxStatus.pending,
        createdAt: at,
        updatedAt: at,
      ),
    );
  }

  SyncEngine engine(ErpApi erp) => SyncEngine(
    db: db,
    erpApi: erp,
    clock: _FixedClock(),
    random: Random(1),
    pull: () async {},
  );

  Future<OutboxEntry> outbox(String id) => (db.select(
    db.outboxEntries,
  )..where((t) => t.entityId.equals(id))).getSingle();

  test(
    'unauthorized retries the entry and stops the rest of the run',
    () async {
      await queue('o1', EntityType.order, 1);
      await queue('o2', EntityType.order, 2);
      final erp = _ScriptedErp(error: ApiException.unauthorized());

      final report = await engine(erp).syncNow();

      expect(erp.submits, 1);
      expect(report.error, isA<UnauthorizedException>());
      expect((await outbox('o1')).status, OutboxStatus.retryableFailure);
      expect((await outbox('o2')).status, OutboxStatus.pending);
    },
  );

  test('a reply without VBELN is retried, not marked synced', () async {
    await queue('o1', EntityType.order, 1);
    final erp = _ScriptedErp(response: const {'d': <String, Object?>{}});

    final report = await engine(erp).syncNow();

    expect(report.failed, 1);
    final row = await outbox('o1');
    expect(row.status, OutboxStatus.retryableFailure);
    expect(row.attempts, 1);
  });

  test('visit and payment rows follow retry and rejection states', () async {
    await queue('v1', EntityType.visit, 1);
    await queue('p1', EntityType.payment, 2);

    await engine(_ScriptedErp(error: ApiException.server(503))).syncNow();
    expect((await db.select(db.visits).getSingle()).status, 'retrying');
    expect((await db.select(db.payments).getSingle()).status, 'retrying');

    await queue('v2', EntityType.visit, 3);
    await engine(
      _ScriptedErp(
        error: ApiException.business(code: 'X', message: 'Not allowed'),
      ),
    ).syncNow();
    final v2 = await (db.select(
      db.visits,
    )..where((t) => t.id.equals('v2'))).getSingle();
    expect(v2.status, 'rejected');
    expect((await outbox('v2')).lastError, 'Not allowed');
  });
}
