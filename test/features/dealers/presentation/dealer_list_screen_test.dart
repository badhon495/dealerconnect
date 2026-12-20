import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/features/dealers/data/dealer_dto.dart';
import 'package:dealerconnect/features/dealers/presentation/dealer_list_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _noDelay(Duration _) async {}

/// Unmounts the tree inside the test body and lets drift's zero-delay
/// stream-cancel timer fire before flutter_test checks for pending timers.
Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  late AppDatabase db;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final updatedAt = DateTime.utc(2026, 12, 20);
    await db.dealersDao.upsertAll([
      for (final record in seedDealers)
        DealerDto.fromSap(record).toCompanion(updatedAt: updatedAt),
    ]);
  });

  tearDown(() async {
    // Closing the database releases drift's query streams between tests.
    await db.close();
  });

  Widget wrap() {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        erpApiProvider.overrideWithValue(
          FakeErpApi(settings: () => settings, delay: _noDelay),
        ),
      ],
      child: const MaterialApp(home: DealerListScreen()),
    );
  }

  testWidgets('renders the seeded dealers from the local database', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.text('Badda Hardware & Paints'), findsOneWidget);
    expect(find.text('Banani Decor House'), findsOneWidget);
    expect(find.text('৳380,000.00 of ৳400,000.00 used'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('typing in the search field filters by name', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('dealer-search')), 'rahman');
    await tester.pumpAndSettle();

    expect(find.text('Rahman Paint House'), findsOneWidget);
    expect(find.text('Badda Hardware & Paints'), findsNothing);

    await _disposeTree(tester);
  });

  testWidgets('search also matches the dealer area', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('dealer-search')), 'uttara');
    await tester.pumpAndSettle();

    expect(find.text('Rahman Paint House'), findsOneWidget);
    expect(find.text('Banani Decor House'), findsNothing);

    await _disposeTree(tester);
  });

  testWidgets('an empty result set shows the empty hint', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('dealer-search')),
      'no-such-dealer',
    );
    await tester.pumpAndSettle();

    expect(find.text('No dealers yet — pull to refresh'), findsOneWidget);

    await _disposeTree(tester);
  });
}
