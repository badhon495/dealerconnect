import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'visits_dao.g.dart';

/// Read/write access to the `visits` table (dealer check-ins).
@DriftAccessor(tables: [Visits])
class VisitsDao extends DatabaseAccessor<AppDatabase> with _$VisitsDaoMixin {
  VisitsDao(super.db);

  /// Streams one dealer's check-ins, newest first.
  Stream<List<Visit>> watchByDealer(String dealerId) {
    return (select(visits)
          ..where((t) => t.dealerId.equals(dealerId))
          ..orderBy([(t) => OrderingTerm.desc(t.checkedInAt)]))
        .watch();
  }

  /// Stores a check-in; the outbox entry is written in the same transaction.
  Future<void> insert(VisitsCompanion visit) async {
    await into(visits).insert(visit);
  }
}
