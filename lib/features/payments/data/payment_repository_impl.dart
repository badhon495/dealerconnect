import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/outbox_dao.dart';
import '../../../core/db/daos/payments_dao.dart';
import '../../../core/db/enums.dart';
import '../../../core/utils/clock.dart';
import '../domain/payment.dart';
import '../domain/payment_repository.dart';
import 'payment_mapper.dart';

/// [PaymentRepository] backed by the local `payments` and `outbox_entries`
/// tables.
class PaymentRepositoryImpl implements PaymentRepository {
  /// Creates the repository; the clock and id generator are injectable so
  /// tests can pin timestamps and force collisions.
  PaymentRepositoryImpl({
    required this.dao,
    required this.outboxDao,
    required this.clock,
    String Function()? generateId,
  }) : _generateId = generateId ?? _uuidV4;

  /// Local payments table the screens read from.
  final PaymentsDao dao;

  /// The queue that carries the payment to the ERP.
  final OutboxDao outboxDao;

  /// Stamps the payment timestamp; injectable so tests are deterministic.
  final Clock clock;

  /// Generates the payment id and the outbox id; injectable for tests.
  final String Function() _generateId;

  @override
  Stream<List<Payment>> watchPaymentsForDealer(String dealerId) {
    return dao
        .watchByDealer(dealerId)
        .map((rows) => rows.map(paymentFromRow).toList(growable: false));
  }

  @override
  Future<Payment> recordPayment({
    required String dealerId,
    required int amountPaisa,
    required String method,
    String? reference,
  }) async {
    if (amountPaisa <= 0) {
      throw ArgumentError.value(
        amountPaisa,
        'amountPaisa',
        'A payment must be positive',
      );
    }

    final now = clock.now();
    final payment = Payment(
      // Generated once, here: the same value is the ERP idempotency key.
      id: _generateId(),
      dealerId: dealerId,
      amountPaisa: amountPaisa,
      method: method,
      reference: reference,
      status: PaymentStatus.pending,
      createdAt: now,
    );

    // Payment and outbox entry must land together or not at all.
    await dao.attachedDatabase.transaction(() async {
      await dao.insert(
        db.PaymentsCompanion.insert(
          id: payment.id,
          dealerId: payment.dealerId,
          amountPaisa: payment.amountPaisa,
          method: payment.method,
          reference: Value(payment.reference),
          status: payment.status.name,
          createdAt: now,
        ),
      );
      await outboxDao.insertEntry(
        db.OutboxEntriesCompanion.insert(
          id: _generateId(),
          entityType: EntityType.payment,
          entityId: payment.id,
          payloadJson: jsonEncode(paymentToSapDto(payment)),
          status: OutboxStatus.pending,
          attempts: const Value(0),
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    return payment;
  }
}

/// Default id source: uuid v4, the same format the ERP expects as a key.
String _uuidV4() => const Uuid().v4();

/// The app's [PaymentRepository]; tests override the database and the clock.
final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  final database = ref.watch(db.appDatabaseProvider);
  return PaymentRepositoryImpl(
    dao: database.paymentsDao,
    outboxDao: database.outboxDao,
    clock: ref.watch(clockProvider),
  );
});
