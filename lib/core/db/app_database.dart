import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'daos/dealers_dao.dart';
import 'daos/orders_dao.dart';
import 'daos/outbox_dao.dart';
import 'daos/payments_dao.dart';
import 'daos/products_dao.dart';
import 'daos/sync_meta_dao.dart';
import 'daos/visits_dao.dart';
import 'enums.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Database that holds all DealerConnect tables.
@DriftDatabase(
  tables: [
    Dealers,
    Products,
    Orders,
    OrderLines,
    Visits,
    Payments,
    OutboxEntries,
    SyncMeta,
  ],
  daos: [
    DealersDao,
    ProductsDao,
    OrdersDao,
    OutboxDao,
    VisitsDao,
    PaymentsDao,
    SyncMetaDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the database with the default connection from
  /// [driftDatabase]: database name `dealerconnect`, sqlite3 wasm on web.
  AppDatabase()
    : super(
        driftDatabase(
          name: 'dealerconnect',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  /// Constructor for tests: opens the database with the given
  /// [executor] instead of creating a real connection.
  // ignore: use_super_parameters
  AppDatabase.forTesting(QueryExecutor executor) : super(executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(products, products.stock);
      }
    },
  );

  /// Deletes every business row (orders, lines, visits, payments, outbox,
  /// dealers, products and sync metadata) in one transaction.
  ///
  /// [keepSyncMetaKey] survives the wipe so the demo controls (network,
  /// failure rate, mock location) still apply after a reset. The caller is
  /// expected to reset the in-memory fake ERP and sync again to repull seed
  /// data.
  Future<void> resetDemoData({String keepSyncMetaKey = 'debug_settings'}) {
    return transaction(() async {
      await delete(orderLines).go();
      await delete(orders).go();
      await delete(visits).go();
      await delete(payments).go();
      await delete(outboxEntries).go();
      await delete(dealers).go();
      await delete(products).go();
      await (delete(
        syncMeta,
      )..where((row) => row.key.isNotIn([keepSyncMetaKey]))).go();
    });
  }
}

/// Provider that exposes the app's single [AppDatabase].
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});
