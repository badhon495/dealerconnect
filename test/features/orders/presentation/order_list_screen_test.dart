import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/features/orders/presentation/order_list_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Unmounts the tree inside the test body and lets drift's zero-delay
/// stream-cancel timer fire before flutter_test checks for pending timers.
Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  late AppDatabase db;

  final now = DateTime.utc(2026, 12, 20, 10);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.dealersDao.upsertAll([
      DealersCompanion.insert(
        id: 'D1',
        name: 'Rahman Paint House',
        creditLimitPaisa: 1000000,
        outstandingPaisa: 250000,
        updatedAt: now,
      ),
    ]);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> insertOrder({
    required String id,
    required String status,
    String? vbeln,
    String? reason,
    int totalPaisa = 42000,
  }) async {
    await db.ordersDao.insertOrder(
      OrdersCompanion.insert(
        id: id,
        dealerId: 'D1',
        status: status,
        totalPaisa: totalPaisa,
        erpOrderNumber: Value(vbeln),
        rejectionReason: Value(reason),
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.ordersDao.insertLines([
      OrderLinesCompanion.insert(
        orderId: id,
        sku: 'DC-EXT-001',
        productName: 'MonsoonShield Exterior Emulsion 1L',
        quantity: 1,
        unitPricePaisa: totalPaisa,
        lineTotalPaisa: totalPaisa,
      ),
    ]);
  }

  Future<void> insertOutbox({
    required String id,
    required String orderId,
    OutboxStatus status = OutboxStatus.pending,
    int attempts = 0,
    DateTime? nextAttemptAt,
    String? lastError,
  }) async {
    await db.outboxDao.insertEntry(
      OutboxEntriesCompanion.insert(
        id: id,
        entityType: EntityType.order,
        entityId: orderId,
        payloadJson: '{}',
        status: status,
        attempts: Value(attempts),
        lastError: Value(lastError),
        nextAttemptAt: Value(nextAttemptAt),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Widget wrap() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        // The app-bar action only needs a quiet run state for this test.
        isSyncingProvider.overrideWith((ref) => Stream<bool>.value(false)),
      ],
      child: const MaterialApp(home: OrderListScreen()),
    );
  }

  testWidgets('renders one status chip per order state from the database', (
    WidgetTester tester,
  ) async {
    await insertOrder(id: 'order-pending', status: 'pending');
    await insertOutbox(id: 'ob-pending', orderId: 'order-pending');

    await insertOrder(id: 'order-syncing', status: 'syncing');
    await insertOutbox(
      id: 'ob-syncing',
      orderId: 'order-syncing',
      status: OutboxStatus.syncing,
    );

    await insertOrder(
      id: 'order-synced',
      status: 'synced',
      vbeln: '0080000001',
    );
    await insertOutbox(
      id: 'ob-synced',
      orderId: 'order-synced',
      status: OutboxStatus.synced,
    );

    final retryAt = DateTime(2026, 12, 20, 10, 5, 30);
    await insertOrder(id: 'order-retrying', status: 'retrying');
    await insertOutbox(
      id: 'ob-retrying',
      orderId: 'order-retrying',
      status: OutboxStatus.retryableFailure,
      attempts: 2,
      nextAttemptAt: retryAt,
      lastError: 'Server unavailable',
    );

    await insertOrder(
      id: 'order-rejected',
      status: 'rejected',
      reason: 'Credit limit exceeded',
    );
    await insertOutbox(
      id: 'ob-rejected',
      orderId: 'order-rejected',
      status: OutboxStatus.rejected,
      lastError: 'Credit limit exceeded',
    );

    await tester.pumpWidget(wrap());
    // Not pumpAndSettle: the syncing chip's spinner never settles.
    await tester.pump();
    await tester.pump();

    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Syncing'), findsOneWidget);
    expect(find.text('VBELN 0080000001'), findsOneWidget);
    expect(find.textContaining('Retrying #2'), findsOneWidget);
    expect(find.textContaining('next try 10:05:30'), findsOneWidget);
    expect(find.text('Rejected'), findsOneWidget);
    expect(find.text('Credit limit exceeded'), findsOneWidget);
    // Dealer name is resolved from the local dealers table for every row.
    expect(find.text('Rahman Paint House'), findsNWidgets(5));

    await _disposeTree(tester);
  });

  testWidgets('shows the empty hint and the never-synced line', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('No orders yet'), findsOneWidget);
    expect(find.text('Never synced'), findsOneWidget);

    await _disposeTree(tester);
  });
}
