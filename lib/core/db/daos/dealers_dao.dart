import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'dealers_dao.g.dart';

/// Read/write access to the `dealers` table.
@DriftAccessor(tables: [Dealers])
class DealersDao extends DatabaseAccessor<AppDatabase> with _$DealersDaoMixin {
  DealersDao(super.db);

  /// Streams all dealers, optionally filtered by a substring of name or area.
  ///
  /// The UI reads from this stream so rows pulled from the ERP appear without
  /// a manual refresh.
  Stream<List<Dealer>> watchAll({String query = ''}) {
    final trimmed = query.trim();
    final statement = select(dealers);
    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      statement.where((t) => t.name.like(pattern) | t.area.like(pattern));
    }
    statement.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return statement.watch();
  }

  /// Streams a single dealer, or `null` when the id is unknown.
  Stream<Dealer?> watchById(String id) {
    return (select(dealers)..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// Inserts or replaces rows pulled from the ERP, keyed by dealer id.
  Future<void> upsertAll(List<DealersCompanion> rows) async {
    if (rows.isEmpty) return;
    await batch((b) => b.insertAllOnConflictUpdate(dealers, rows));
  }
}
