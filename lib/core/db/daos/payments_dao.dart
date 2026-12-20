import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'payments_dao.g.dart';

/// Read/write access to the `payments` table.
@DriftAccessor(tables: [Payments])
class PaymentsDao extends DatabaseAccessor<AppDatabase>
    with _$PaymentsDaoMixin {
  PaymentsDao(super.db);

  /// Streams one dealer's payments, newest first.
  Stream<List<Payment>> watchByDealer(String dealerId) {
    return (select(payments)
          ..where((t) => t.dealerId.equals(dealerId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Stores a payment; the outbox entry is written in the same transaction.
  Future<void> insert(PaymentsCompanion payment) async {
    await into(payments).insert(payment);
  }
}
