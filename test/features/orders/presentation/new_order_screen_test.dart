import 'dart:async';

import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/db/app_database.dart' as database;
import 'package:dealerconnect/features/orders/presentation/new_order_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Unmounts the tree inside the test body and lets drift's zero-delay
/// stream-cancel timer fire before flutter_test checks for pending timers.
Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  late database.AppDatabase db;

  final updatedAt = DateTime.utc(2026, 12, 20);

  setUp(() async {
    db = database.AppDatabase.forTesting(NativeDatabase.memory());
    await db.dealersDao.upsertAll([
      database.DealersCompanion.insert(
        id: '0000100023',
        name: 'Rahman Paint House',
        area: const Value('Uttara'),
        creditLimitPaisa: 50000000,
        outstandingPaisa: 48750000,
        updatedAt: updatedAt,
      ),
      database.DealersCompanion.insert(
        id: '0000100024',
        name: 'Mirpur Paint Palace',
        area: const Value('Mirpur'),
        creditLimitPaisa: 60000000,
        outstandingPaisa: 21000000,
        updatedAt: updatedAt,
      ),
    ]);
    await db.productsDao.upsertAll([
      database.ProductsCompanion.insert(
        sku: 'DC-EXT-001',
        name: 'MonsoonShield Exterior Emulsion 1L',
        unit: const Value('L'),
        pricePaisa: 42000,
        stock: const Value(1),
      ),
      database.ProductsCompanion.insert(
        sku: 'DC-EXT-004',
        name: 'MonsoonShield Exterior Emulsion 4L',
        unit: const Value('L'),
        pricePaisa: 158000,
        stock: const Value(0),
      ),
    ]);
  });

  tearDown(() async {
    await db.close();
  });

  late GoRouter router;

  Widget wrap({String? dealerId, String? from}) {
    router = GoRouter(
      initialLocation: Uri(
        path: '/orders/new',
        queryParameters: {'dealerId': ?dealerId, 'from': ?from},
      ).toString(),
      routes: [
        GoRoute(
          path: '/dealers/:id',
          builder: (context, state) =>
              Scaffold(body: Text('Dealer ${state.pathParameters['id']}')),
        ),
        GoRoute(
          path: '/orders/new',
          builder: (context, state) => NewOrderScreen(
            dealerId: state.uri.queryParameters['dealerId'],
            fromOrderId: state.uri.queryParameters['from'],
          ),
        ),
        GoRoute(
          path: '/orders/:id',
          builder: (context, state) =>
              Scaffold(body: Text('Order ${state.pathParameters['id']}')),
        ),
      ],
    );
    return ProviderScope(
      overrides: [
        database.appDatabaseProvider.overrideWithValue(db),
        erpApiProvider.overrideWithValue(
          FakeErpApi(
            settings: () => const DebugSettings(),
            delay: (_) async {},
          ),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('without a dealerId the screen offers a dealer dropdown', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('Choose the dealer for this order'), findsOneWidget);
    expect(find.byKey(const Key('new-order-dealer-dropdown')), findsOneWidget);

    await tester.tap(find.byKey(const Key('new-order-dealer-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mirpur Paint Palace (0000100024)').last);
    await tester.pumpAndSettle();

    expect(find.text('Mirpur Paint Palace'), findsOneWidget);
    expect(find.byKey(const Key('new-order-submit')), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('shows the pre-selected dealer and disables submit while empty', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100024'));
    await tester.pumpAndSettle();

    expect(find.text('Mirpur Paint Palace'), findsOneWidget);
    expect(find.text('৳390,000.00'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('new-order-submit')))
          .onPressed,
      isNull,
    );
    expect(
      find.text('No lines yet — pick a product, scan, or type a SKU'),
      findsOneWidget,
    );

    await _disposeTree(tester);
  });

  testWidgets('manual SKU entry reports an unknown product', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100024'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('new-order-sku-field')),
      'DC-NOPE',
    );
    await tester.tap(find.byKey(const Key('new-order-add-sku')));
    await tester.pumpAndSettle();

    expect(find.text('Unknown product DC-NOPE'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('a valid SKU adds a line, warns over credit and submits', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100023'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('new-order-sku-field')),
      'DC-EXT-004',
    );
    await tester.tap(find.byKey(const Key('new-order-add-sku')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('new-order-line-DC-EXT-004')), findsOneWidget);
    expect(find.byKey(const Key('new-order-total')), findsOneWidget);
    // 8 x ৳1,580 = ৳12,640 against ৳12,500 available credit.
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.byKey(const Key('new-order-increment-DC-EXT-004')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This order exceeds available credit by ৳140.00. '
        'The ERP will likely reject it.',
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('new-order-submit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('new-order-submit')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('new-order-submit')));
    await tester.pumpAndSettle();

    final orders = await db.select(db.orders).get();
    expect(orders, hasLength(1));
    expect(orders.single.dealerId, '0000100023');
    expect(orders.single.totalPaisa, 1264000);
    expect(find.text('Order saved — will sync when online'), findsOneWidget);
    expect(find.text('Order ${orders.single.id}'), findsOneWidget);
    expect(await db.select(db.orderLines).get(), hasLength(1));
    expect(await db.select(db.outboxEntries).get(), hasLength(1));

    await _disposeTree(tester);
  });

  testWidgets('after submit, back returns to the screen that opened the order', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100023'));
    router.go('/dealers/0000100023');
    await tester.pumpAndSettle();
    unawaited(router.push('/orders/new?dealerId=0000100023'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('new-order-sku-field')),
      'DC-EXT-004',
    );
    await tester.tap(find.byKey(const Key('new-order-add-sku')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('new-order-submit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-order-submit')));
    await tester.pumpAndSettle();

    final order = (await db.select(db.orders).get()).single;
    expect(find.text('Order ${order.id}'), findsOneWidget);
    // Android's back button pops; the dealer screen must still be there.
    expect(router.canPop(), isTrue);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Dealer 0000100023'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('shows stock in the picker and warns above stock on the line', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100024'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('new-order-add-product')));
    await tester.pumpAndSettle();
    expect(find.text('DC-EXT-004 • per L • Out of stock'), findsOneWidget);
    await tester.tap(find.text('DC-EXT-001 • per L • 1 in stock'));
    await tester.pumpAndSettle();

    expect(find.text('1 in stock'), findsOneWidget);
    await tester.tap(find.byKey(const Key('new-order-increment-DC-EXT-001')));
    await tester.pumpAndSettle();
    expect(
      find.text('1 in stock — the rest will be backordered'),
      findsOneWidget,
    );
    // Only a warning: the ERP decides, so the order can still be placed.
    await tester.scrollUntilVisible(
      find.byKey(const Key('new-order-submit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('new-order-submit')))
          .onPressed,
      isNotNull,
    );

    await _disposeTree(tester);
  });

  testWidgets('quantity stepper and remove act on the line', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap(dealerId: '0000100024'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('new-order-sku-field')),
      'DC-EXT-001',
    );
    await tester.tap(find.byKey(const Key('new-order-add-sku')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('new-order-increment-DC-EXT-001')));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new-order-decrement-DC-EXT-001')));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new-order-remove-DC-EXT-001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-order-line-DC-EXT-001')), findsNothing);

    await _disposeTree(tester);
  });

  testWidgets('Edit & resubmit preloads the rejected order lines', (
    WidgetTester tester,
  ) async {
    await db.ordersDao.insertOrder(
      database.OrdersCompanion.insert(
        id: 'rejected-1',
        dealerId: '0000100023',
        status: 'rejected',
        totalPaisa: 316000,
        rejectionReason: const Value('Order exceeds credit limit'),
        createdAt: updatedAt,
        updatedAt: updatedAt,
      ),
    );
    await db.ordersDao.insertLines([
      database.OrderLinesCompanion.insert(
        orderId: 'rejected-1',
        sku: 'DC-EXT-004',
        productName: 'MonsoonShield Exterior Emulsion 4L',
        quantity: 2,
        unitPricePaisa: 158000,
        lineTotalPaisa: 316000,
      ),
    ]);

    await tester.pumpWidget(wrap(dealerId: '0000100023', from: 'rejected-1'));
    await tester.pumpAndSettle();

    expect(find.text('MonsoonShield Exterior Emulsion 4L'), findsOneWidget);
    expect(find.text('৳3,160.00'), findsWidgets);

    await _disposeTree(tester);
  });
}
