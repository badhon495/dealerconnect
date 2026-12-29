import 'package:drift/drift.dart' show Value;

import '../../../core/db/app_database.dart' as db;
import '../../../core/erp/sap_fields.dart';
import '../domain/product.dart';

/// SAP-shaped product record (`MATNR`, `MAKTX`, ...) and its mappings.
///
/// SAP field names stay in the data layer; the rest of the app only sees
/// [Product]'s readable names.
class ProductDto {
  /// Creates a DTO with values already normalised to domain units.
  const ProductDto({
    required this.sku,
    required this.name,
    required this.unit,
    required this.pricePaisa,
    required this.qrPayload,
    this.stock,
  });

  /// Unit assumed when SAP has no base unit of measure for a material.
  static const String defaultUnit = 'PC';

  /// Maps one Gateway material record.
  ///
  /// `MATNR` and `MAKTX` are required ([FormatException] otherwise); the unit
  /// defaults to [defaultUnit], the price to 0 and the QR payload to the SKU.
  factory ProductDto.fromSap(Map<String, Object?> sap) {
    final sku = sapRequiredText(sap['MATNR'], 'MATNR');
    return ProductDto(
      sku: sku,
      name: sapRequiredText(sap['MAKTX'], 'MAKTX'),
      unit: sapOptionalText(sap['MEINS']) ?? defaultUnit,
      pricePaisa: sapAmountPaisa(sap['NETPR'], 'NETPR'),
      qrPayload: sapOptionalText(sap['ZZQR']) ?? sku,
      stock: sapStock(sap['LABST']),
    );
  }

  /// Material number (`MATNR`), trimmed.
  final String sku;

  /// Material description (`MAKTX`), trimmed.
  final String name;

  /// Base unit of measure (`MEINS`), never blank.
  final String unit;

  /// Net price (`NETPR`) in paisa.
  final int pricePaisa;

  /// QR payload (`ZZQR`); defaults to [sku] so scanning and typing agree.
  final String qrPayload;

  /// Unrestricted stock (`LABST`) in whole packs; null when not known.
  final int? stock;

  /// Converts to the model the catalogue and order picker use.
  Product toDomain() {
    return Product(
      sku: sku,
      name: name,
      unit: unit,
      pricePaisa: pricePaisa,
      qrPayload: qrPayload,
      stock: stock,
    );
  }

  /// Builds the `products` row written by a pull.
  db.ProductsCompanion toCompanion() {
    return db.ProductsCompanion.insert(
      sku: sku,
      name: name,
      unit: Value(unit),
      pricePaisa: pricePaisa,
      qrPayload: Value(qrPayload),
      stock: Value(stock),
    );
  }
}

/// Maps a stored `products` row back to the domain model.
///
/// Rows written before a unit or QR payload was known fall back to the same
/// defaults as [ProductDto.fromSap].
Product productFromRow(db.Product row) {
  return Product(
    sku: row.sku,
    name: row.name,
    unit: row.unit ?? ProductDto.defaultUnit,
    pricePaisa: row.pricePaisa,
    qrPayload: row.qrPayload ?? row.sku,
    stock: row.stock,
  );
}
