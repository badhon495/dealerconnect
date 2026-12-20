import 'package:dealerconnect/core/erp/odata.dart';
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/core/erp/seed/seed_products.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('seedDealers', () {
    test('has 15 unique dealers with valid SAP fields', () {
      expect(seedDealers, hasLength(15));
      final ids = seedDealers.map((d) => d['KUNNR']).toSet();
      expect(ids, hasLength(15));
      for (final dealer in seedDealers) {
        expect(dealer['KUNNR'], matches(RegExp(r'^\d{10}$')));
        expect(dealer['NAME1'], isA<String>());
        expect(dealer['ORT01'], isA<String>());
        expect(
          parseSapAmountToPaisa(dealer['KLIMK']! as String),
          greaterThan(0),
        );
        final limit = parseSapAmountToPaisa(dealer['KLIMK']! as String);
        final outstanding = parseSapAmountToPaisa(dealer['SKFOR']! as String);
        expect(outstanding, inInclusiveRange(0, limit));
        expect(
          double.parse(dealer['ZZLAT']! as String),
          inInclusiveRange(23.5, 24.2),
        );
        expect(
          double.parse(dealer['ZZLNG']! as String),
          inInclusiveRange(90.2, 90.6),
        );
      }
    });

    test('has at least 2 dealers within 5% of their credit limit', () {
      final nearLimit = seedDealers.where((d) {
        final limit = parseSapAmountToPaisa(d['KLIMK']! as String);
        final outstanding = parseSapAmountToPaisa(d['SKFOR']! as String);
        return (limit - outstanding) / limit <= 0.05;
      });
      expect(nearLimit.length, greaterThanOrEqualTo(2));
    });
  });

  group('seedProducts', () {
    test(
      'has 20 unique products with valid SAP fields and QR equal to SKU',
      () {
        expect(seedProducts, hasLength(20));
        expect(seedProducts.map((p) => p['MATNR']).toSet(), hasLength(20));
        for (final product in seedProducts) {
          final sku = product['MATNR']! as String;
          expect(sku, startsWith('DC-'));
          expect(product['MAKTX'], isA<String>());
          expect(product['MEINS'], isIn(<String>['L', 'KG', 'PC']));
          expect(
            parseSapAmountToPaisa(product['NETPR']! as String),
            greaterThan(0),
          );
          expect(product['ZZQR'], sku);
        }
      },
    );
  });
}
