import 'product.dart';

/// Read/pull boundary for the product (material master) catalogue.
///
/// The order screen and the picker read the local database through these
/// streams; [pullFromErp] refreshes it from the ERP.
abstract class ProductRepository {
  /// Streams products whose name or SKU contains [query].
  Stream<List<Product>> watchProducts({String query = ''});

  /// Looks up a scanned SKU in the local database; `null` when unknown.
  Future<Product?> findBySku(String sku);

  /// Pulls product master data from the ERP into the local database.
  Future<void> pullFromErp();
}
