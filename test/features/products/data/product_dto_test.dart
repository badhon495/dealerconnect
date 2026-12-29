import 'package:dealerconnect/core/db/app_database.dart' as db;
import 'package:dealerconnect/core/erp/seed/seed_products.dart';
import 'package:dealerconnect/features/products/data/product_dto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProductDto.fromSap', () {
    test('maps a normal seed record', () {
      final dto = ProductDto.fromSap(seedProducts.first);

      expect(dto.sku, 'DC-EXT-001');
      expect(dto.name, 'MonsoonShield Exterior Emulsion 1L');
      expect(dto.unit, 'L');
      expect(dto.pricePaisa, 42000);
      expect(dto.qrPayload, 'DC-EXT-001');

      final product = dto.toDomain();
      expect(product.sku, 'DC-EXT-001');
      expect(product.pricePaisa, 42000);
      expect(product.stock, 240);
    });

    test('parses every seed product', () {
      for (final sap in seedProducts) {
        final product = ProductDto.fromSap(sap).toDomain();

        expect(product.sku, sap['MATNR'], reason: 'MATNR of $sap');
        expect(product.name, sap['MAKTX'], reason: 'MAKTX of $sap');
        expect(product.unit, sap['MEINS'], reason: 'MEINS of $sap');
        expect(product.pricePaisa, greaterThan(0));
        expect(product.qrPayload, product.sku);
      }
    });

    test('defaults missing or blank optional fields', () {
      final dto = ProductDto.fromSap(<String, Object?>{
        'MATNR': '  DC-TEST-001  ',
        'MAKTX': '  Test Product  ',
        'MEINS': '   ',
        'NETPR': '',
        'ZZQR': null,
      });

      expect(dto.sku, 'DC-TEST-001');
      expect(dto.name, 'Test Product');
      expect(dto.unit, 'PC');
      expect(dto.pricePaisa, 0);
      expect(dto.qrPayload, 'DC-TEST-001');
    });

    test('accepts numbers as well as strings for amounts and SKU', () {
      final dto = ProductDto.fromSap(<String, Object?>{
        'MATNR': 12345,
        'MAKTX': 'Numeric Product',
        'MEINS': 'KG',
        'NETPR': 420.5,
        'ZZQR': 12345,
      });

      expect(dto.sku, '12345');
      expect(dto.unit, 'KG');
      expect(dto.pricePaisa, 42050);
      expect(dto.qrPayload, '12345');
    });

    test('throws when MATNR or MAKTX is missing or blank', () {
      final invalid = <Map<String, Object?>>[
        <String, Object?>{},
        <String, Object?>{'MATNR': 'DC-EXT-001'},
        <String, Object?>{'MAKTX': 'MonsoonShield Exterior Emulsion 1L'},
        <String, Object?>{'MATNR': '   ', 'MAKTX': 'Name'},
        <String, Object?>{'MATNR': 'DC-EXT-001', 'MAKTX': '  '},
        <String, Object?>{'MATNR': null, 'MAKTX': 'Name'},
        <String, Object?>{'MATNR': 'DC-EXT-001', 'MAKTX': <String>[]},
      ];

      for (final sap in invalid) {
        expect(
          () => ProductDto.fromSap(sap),
          throwsFormatException,
          reason: 'should reject $sap',
        );
      }
    });

    test('throws on a malformed NETPR instead of silently zeroing it', () {
      expect(
        () => ProductDto.fromSap(<String, Object?>{
          'MATNR': 'DC-EXT-001',
          'MAKTX': 'Name',
          'NETPR': 'free',
        }),
        throwsFormatException,
      );
    });
  });

  group('toCompanion and productFromRow', () {
    test('builds a products companion and round-trips the row', () {
      final companion = ProductDto.fromSap(seedProducts.first).toCompanion();

      expect(companion.sku.value, 'DC-EXT-001');
      expect(companion.name.value, 'MonsoonShield Exterior Emulsion 1L');
      expect(companion.unit.value, 'L');
      expect(companion.pricePaisa.value, 42000);
      expect(companion.qrPayload.value, 'DC-EXT-001');
      expect(companion.stock.value, 240);

      final product = productFromRow(
        const db.Product(
          sku: 'DC-EXT-001',
          name: 'MonsoonShield Exterior Emulsion 1L',
          unit: 'L',
          pricePaisa: 42000,
          qrPayload: 'DC-EXT-001',
          stock: 240,
        ),
      );

      expect(product.sku, 'DC-EXT-001');
      expect(product.name, 'MonsoonShield Exterior Emulsion 1L');
      expect(product.unit, 'L');
      expect(product.pricePaisa, 42000);
      expect(product.qrPayload, 'DC-EXT-001');
      expect(product.stock, 240);
    });

    test('row fallback fills null unit with PC and null QR with the SKU', () {
      final product = productFromRow(
        const db.Product(
          sku: 'DC-TEST-001',
          name: 'Test Product',
          pricePaisa: 100,
        ),
      );

      expect(product.unit, ProductDto.defaultUnit);
      expect(product.qrPayload, 'DC-TEST-001');
      expect(product.stockLabel, 'Stock unknown');
    });
  });
}
