import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/features/dealers/data/dealer_dto.dart';
import 'package:dealerconnect/features/dealers/presentation/dealer_list_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

  Widget wrapChild(Widget child) {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        erpApiProvider.overrideWithValue(
          FakeErpApi(settings: () => settings, delay: _noDelay),
        ),
      ],
      child: child,
    );
  }

  Widget wrap() {
    return wrapChild(const MaterialApp(home: DealerListScreen()));
  }

  /// The dealer routes as the app wires them, so `context.go` works in tests.
  GoRouter dealersRouter() {
    return GoRouter(
      initialLocation: '/dealers',
      routes: [
        GoRoute(
          path: '/dealers',
          builder: (context, state) => const DealerListScreen(),
        ),
        GoRoute(
          path: '/dealers/:id',
          builder: (context, state) =>
              DealerDetailRoute(dealerId: state.pathParameters['id']!),
        ),
      ],
    );
  }

  Widget wrapRouter(GoRouter router) {
    return wrapChild(MaterialApp.router(routerConfig: router));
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

  testWidgets('the first load shows a spinner, not an empty hint', (
    WidgetTester tester,
  ) async {
    await db.delete(db.dealers).go();
    await tester.pumpWidget(wrap());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    expect(find.textContaining('No dealers yet'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsWidgets);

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

    expect(find.text('No dealers match "no-such-dealer"'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets(
    'wide layout shows the list and the selected dealer side by side',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = dealersRouter();
      await tester.pumpWidget(wrapRouter(router));
      await tester.pumpAndSettle();

      // Both panes exist, with the hint in the detail pane until one is picked.
      expect(find.byKey(const Key('dealer-search')), findsOneWidget);
      expect(find.byKey(const Key('dealer-detail-empty')), findsOneWidget);

      final firstTile = tester.widget<ListTile>(find.byType(ListTile).first);
      final dealerId = (firstTile.key! as ValueKey<String>).value.substring(
        'dealer-'.length,
      );
      await tester.tap(find.byType(ListTile).first);
      await tester.pumpAndSettle();

      // Selection happened in place and the URL now carries the dealer id.
      expect(find.byKey(const Key('dealer-detail-empty')), findsNothing);
      expect(find.text('Credit usage'), findsOneWidget);
      expect(
        router.routerDelegate.currentConfiguration.uri.path,
        '/dealers/$dealerId',
      );

      await _disposeTree(tester);
    },
  );

  testWidgets('narrow layout shows only the list', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(wrap());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dealer-search')), findsOneWidget);
    expect(find.text('Badda Hardware & Paints'), findsOneWidget);
    expect(find.byKey(const Key('dealer-detail-empty')), findsNothing);
    expect(find.text('Select a dealer'), findsNothing);

    await _disposeTree(tester);
  });
}
