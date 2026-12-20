import 'package:dealerconnect/app/sync_status_action.dart';
import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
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

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Widget wrap() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        isSyncingProvider.overrideWith((ref) => Stream<bool>.value(false)),
      ],
      child: MaterialApp(
        home: Scaffold(appBar: AppBar(actions: const [SyncStatusAction()])),
      ),
    );
  }

  testWidgets('badge shows the pending count and disappears at zero', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-status-action')), findsOneWidget);
    expect(find.text('0'), findsNothing, reason: 'hidden at zero');

    await db.outboxDao.insertEntry(
      OutboxEntriesCompanion.insert(
        id: 'ob-1',
        entityType: EntityType.order,
        entityId: 'order-1',
        payloadJson: '{}',
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);

    // A synced entry no longer counts as pending.
    await db.outboxDao.updateEntry(
      'ob-1',
      const OutboxEntriesCompanion(status: Value(OutboxStatus.synced)),
    );
    await tester.pumpAndSettle();
    expect(find.text('1'), findsNothing);

    await _disposeTree(tester);
  });

  test('syncSummary words the demo cases', () {
    expect(
      syncSummary(const SyncReport(pushed: 2, rejected: 1), waiting: 0),
      'Synced 2 · 1 rejected',
    );
    expect(
      syncSummary(
        const SyncReport(error: NetworkException('offline')),
        waiting: 3,
      ),
      'Offline — 3 waiting',
    );
    expect(
      syncSummary(const SyncReport(pulled: true), waiting: 0),
      'All up to date',
    );
  });
}
