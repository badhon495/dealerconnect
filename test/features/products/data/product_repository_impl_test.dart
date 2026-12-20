import 'dart:math';

import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/features/products/data/product_repository_impl.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ProductRepositoryImpl repository;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repository = ProductRepositoryImpl(
      dao: db.productsDao,
      erpApi: FakeErpApi(
        settings: () => const DebugSettings(),
        random: Random(1),
        delay: (_) async {},
      ),
    );
    await repository.pullFromErp();
  });

  tearDown(() => db.close());

  test('findBySku ignores case and surrounding spaces', () async {
    final product = await repository.findBySku('  dc-ext-020 ');
    expect(product?.sku, 'DC-EXT-020');
  });

  test('findBySku returns null for an unknown SKU', () async {
    expect(await repository.findBySku('NOPE-1'), isNull);
  });
}
