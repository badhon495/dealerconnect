import 'dart:convert';

import 'package:dealerconnect/core/db/app_database.dart' as database;
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/odata.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/dealers/data/dealer_repository_impl.dart';
import 'package:dealerconnect/features/payments/data/payment_repository_impl.dart';
import 'package:dealerconnect/features/payments/domain/payment.dart';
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

  setUp(() {
    db = database.AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  PaymentRepositoryImpl repository({String Function()? generateId}) {
    return PaymentRepositoryImpl(
      dao: db.paymentsDao,
      outboxDao: db.outboxDao,
      clock: _FixedClock(now),
      generateId: generateId ?? _SequenceIds().call,
    );
  }

  test(
    'recordPayment writes the payment and a pending outbox entry the fake ERP accepts',
    () async {
      final payment = await repository().recordPayment(
        dealerId: '0000100024',
        amountPaisa: 125050,
        method: 'mobile_wallet',
        reference: 'MW12345678',
      );

      expect(payment.id, 'id-0');
      expect(payment.dealerId, '0000100024');
      expect(payment.amountPaisa, 125050);
      expect(payment.method, 'mobile_wallet');
      expect(payment.reference, 'MW12345678');
      expect(payment.status, PaymentStatus.pending);
      expect(payment.createdAt, now);

      final paymentRow = await db.select(db.payments).getSingle();
      expect(paymentRow.id, payment.id);
      expect(paymentRow.dealerId, '0000100024');
      expect(paymentRow.amountPaisa, 125050);
      expect(paymentRow.method, 'mobile_wallet');
      expect(paymentRow.reference, 'MW12345678');
      expect(paymentRow.status, 'pending');
      expect(paymentRow.createdAt, now);

      final outboxRow = await db.select(db.outboxEntries).getSingle();
      expect(outboxRow.id, 'id-1');
      expect(outboxRow.entityType, EntityType.payment);
      expect(outboxRow.entityId, payment.id);
      expect(outboxRow.status, OutboxStatus.pending);
      expect(outboxRow.attempts, 0);
      expect(outboxRow.createdAt, now);
      expect(outboxRow.updatedAt, now);

      final payload = Map<String, Object?>.from(
        jsonDecode(outboxRow.payloadJson) as Map,
      );
      expect(payload['KUNNR'], '0000100024');
      expect(payload['ZZCLIENT_ID'], payment.id);
      expect(payload['WRBTR'], '1250.50');
      expect(payload['ZZREF'], 'MW12345678');

      // The real boundary (FakeErpApi) must accept the stored payload as-is.
      final api = FakeErpApi(
        settings: () =>
            const DebugSettings(minLatencyMs: 0, maxLatencyMs: 0),
        delay: _noDelay,
      );
      final response = await api.submitPayment(
        payload,
        idempotencyKey: payment.id,
      );
      final entity = unwrapEntity(response);
      expect(entity['ZZPAY_ID'], startsWith('PAY-'));
      expect(entity['WRBTR'], '1250.50');

      final watched = await repository()
          .watchPaymentsForDealer('0000100024')
          .first;
      expect(watched.single.id, payment.id);
    },
  );

  test('a failing outbox insert rolls the payment back', () async {
    // A fixed id generator makes the outbox insert collide with this row.
    const fixedId = 'fixed-id';
    await db.outboxDao.insertEntry(
      database.OutboxEntriesCompanion.insert(
        id: fixedId,
        entityType: EntityType.payment,
        entityId: 'already-queued',
        payloadJson: '{}',
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final repo = repository(generateId: () => fixedId);

    await expectLater(
      repo.recordPayment(
        dealerId: '0000100024',
        amountPaisa: 100000,
        method: 'mobile_wallet',
      ),
      throwsA(isA<Exception>()),
    );

    expect(await db.select(db.payments).get(), isEmpty);
    final outboxRows = await db.select(db.outboxEntries).get();
    expect(outboxRows, hasLength(1));
    expect(outboxRows.single.entityId, 'already-queued');
  });

  test('a non-positive amount is rejected before touching the database', () {
    expect(
      () => repository().recordPayment(
        dealerId: '0000100024',
        amountPaisa: 0,
        method: 'cash',
      ),
      throwsArgumentError,
    );
  });

  test(
    'SyncEngine syncs a payment and the pulled dealer outstanding drops',
    () async {
      const dealerId = '0000100024';
      const startOutstandingPaisa = 21000000;
      const amountPaisa = 150000;
      const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
      final api = FakeErpApi(settings: () => settings, delay: _noDelay);
      final clock = _FixedClock(now);

      final payment = await repository().recordPayment(
        dealerId: dealerId,
        amountPaisa: amountPaisa,
        method: 'mobile_wallet',
        reference: 'MW87654321',
      );
      final dealerRepo = DealerRepositoryImpl(
        dao: db.dealersDao,
        erpApi: api,
        clock: clock,
      );
      final engine = SyncEngine(
        db: db,
        erpApi: api,
        clock: clock,
        pull: dealerRepo.pullFromErp,
      );

      final report = await engine.syncNow();

      expect(report.pushed, 1);
      expect(report.failed, 0);
      expect(report.rejected, 0);
      expect(report.pulled, isTrue);
      expect(report.error, isNull);

      final paymentRow = await (db.select(
        db.payments,
      )..where((t) => t.id.equals(payment.id))).getSingle();
      expect(paymentRow.status, 'synced');
      final outboxRow = await db.select(db.outboxEntries).getSingle();
      expect(outboxRow.status, OutboxStatus.synced);

      // The pull ran after the push, so SKFOR already includes the payment.
      final dealerRow = await (db.select(
        db.dealers,
      )..where((t) => t.id.equals(dealerId))).getSingle();
      expect(dealerRow.outstandingPaisa, startOutstandingPaisa - amountPaisa);
    },
  );
}
