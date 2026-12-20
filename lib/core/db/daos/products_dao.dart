import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'products_dao.g.dart';

/// Read/write access to the `products` table.
@DriftAccessor(tables: [Products])
class ProductsDao extends DatabaseAccessor<AppDatabase>
    with _$ProductsDaoMixin {
  ProductsDao(super.db);

  /// Streams products, optionally filtered by a substring of name or SKU.
  Stream<List<Product>> watchAll({String query = ''}) {
    final trimmed = query.trim();
    final statement = select(products);
    if (trimmed.isNotEmpty) {
      final pattern = '%$trimmed%';
      statement.where((t) => t.name.like(pattern) | t.sku.like(pattern));
    }
    statement.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return statement.watch();
  }

  /// Looks up a product by its scanned SKU; `null` when unknown.
  Future<Product?> findBySku(String sku) {
    return (select(
      products,
    )..where((t) => t.sku.equals(sku))).getSingleOrNull();
  }

  /// Inserts or replaces rows pulled from the ERP, keyed by SKU.
  Future<void> upsertAll(List<ProductsCompanion> rows) async {
    if (rows.isEmpty) return;
    await batch((b) => b.insertAllOnConflictUpdate(products, rows));
  }
}
