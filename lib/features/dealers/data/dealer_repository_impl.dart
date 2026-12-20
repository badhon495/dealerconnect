import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/dealers_dao.dart';
import '../../../core/erp/erp_api.dart';
import '../../../core/erp/fake_erp_api.dart';
import '../../../core/erp/odata.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/logger.dart';
import '../domain/dealer.dart';
import '../domain/dealer_repository.dart';
import 'dealer_dto.dart';

/// [DealerRepository] backed by the local `dealers` table and an ERP pull.
class DealerRepositoryImpl implements DealerRepository {
  /// Creates the repository; the DAO, ERP and clock are injectable for tests.
  DealerRepositoryImpl({
    required this.dao,
    required this.erpApi,
    required this.clock,
  });

  /// Local table the UI reads from.
  final DealersDao dao;

  /// Source of dealer master data (fake in the demo).
  final ErpApi erpApi;

  /// Stamps `updatedAt` on pulled rows; injectable so tests are deterministic.
  final Clock clock;

  @override
  Stream<List<Dealer>> watchDealers({String query = ''}) {
    return dao
        .watchAll(query: query)
        .map((rows) => rows.map(dealerFromRow).toList(growable: false));
  }

  @override
  Stream<Dealer?> watchDealer(String dealerId) {
    return dao
        .watchById(dealerId)
        .map((row) => row == null ? null : dealerFromRow(row));
  }

  @override
  Future<void> pullFromErp() async {
    final records = unwrapList(await erpApi.fetchDealers());
    final pulledAt = clock.now();
    final rows = <db.DealersCompanion>[];
    for (final record in records) {
      try {
        rows.add(DealerDto.fromSap(record).toCompanion(updatedAt: pulledAt));
      } on FormatException catch (error) {
        // One broken master record must not block the rest of the pull.
        log('Skipping malformed dealer record: $error');
      }
    }
    await dao.upsertAll(rows);
  }
}

/// The app's [DealerRepository]; tests override the ERP and the database.
final dealerRepositoryProvider = Provider<DealerRepository>((ref) {
  return DealerRepositoryImpl(
    dao: ref.watch(db.appDatabaseProvider).dealersDao,
    erpApi: ref.watch(erpApiProvider),
    clock: ref.watch(clockProvider),
  );
});
