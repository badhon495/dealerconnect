import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/products_dao.dart';
import '../../../core/erp/erp_api.dart';
import '../../../core/erp/fake_erp_api.dart';
import '../../../core/erp/odata.dart';
import '../../../core/utils/logger.dart';
import '../domain/product.dart';
import '../domain/product_repository.dart';
import 'product_dto.dart';

/// [ProductRepository] backed by the local `products` table and an ERP pull.
class ProductRepositoryImpl implements ProductRepository {
  /// Creates the repository; the DAO and ERP are injectable for tests.
  ProductRepositoryImpl({required this.dao, required this.erpApi});

  /// Local table the UI reads from.
  final ProductsDao dao;

  /// Source of product master data (fake in the demo).
  final ErpApi erpApi;

  @override
  Stream<List<Product>> watchProducts({String query = ''}) {
    return dao
        .watchAll(query: query)
        .map((rows) => rows.map(productFromRow).toList(growable: false));
  }

  @override
  Future<Product?> findBySku(String sku) async {
    // SKUs are stored upper-case; reps often type them in lower case.
    final row = await dao.findBySku(sku.trim().toUpperCase());
    return row == null ? null : productFromRow(row);
  }

  @override
  Future<void> pullFromErp() async {
    final records = unwrapList(await erpApi.fetchProducts());
    final rows = <db.ProductsCompanion>[];
    for (final record in records) {
      try {
        rows.add(ProductDto.fromSap(record).toCompanion());
      } on FormatException catch (error) {
        // A single malformed material must not fail the whole catalogue pull.
        log('Skipping malformed product record: $error');
      }
    }
    await dao.upsertAll(rows);
  }
}

/// The app's [ProductRepository]; tests override the ERP and the database.
final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepositoryImpl(
    dao: ref.watch(db.appDatabaseProvider).productsDao,
    erpApi: ref.watch(erpApiProvider),
  );
});
