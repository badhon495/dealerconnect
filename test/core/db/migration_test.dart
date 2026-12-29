import 'package:dealerconnect/core/db/app_database.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('upgrading from v1 adds stock and keeps the saved rows', () async {
    final db = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) => raw
          ..execute(
            'CREATE TABLE products (sku TEXT NOT NULL PRIMARY KEY, '
            'name TEXT NOT NULL, unit TEXT, price_paisa INTEGER NOT NULL, '
            'qr_payload TEXT)',
          )
          ..execute(
            "INSERT INTO products VALUES ('SKU-1', 'Paint', 'L', 100, 'SKU-1')",
          )
          ..execute('PRAGMA user_version = 1'),
      ),
    );
    addTearDown(db.close);

    final product = await db.productsDao.findBySku('SKU-1');
    expect(product?.name, 'Paint');
    expect(product?.stock, isNull);
  });
}
