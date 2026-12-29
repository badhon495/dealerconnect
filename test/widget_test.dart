import 'package:dealerconnect/app/app.dart';
import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/storage/token_storage.dart';
import 'package:dealerconnect/features/auth/data/auth_repository_impl.dart';
import 'package:dealerconnect/features/auth/domain/auth_repository.dart';
import 'package:dealerconnect/features/auth/domain/auth_session.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoggedOutAuthRepository implements AuthRepository {
  @override
  Future<AuthSession?> restore() async => null;

  @override
  Future<AuthSession> login(String username, String password) {
    throw UnimplementedError();
  }

  @override
  Future<AuthSession> refresh() {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}
}

Future<void> _noDelay(Duration _) async {}

/// Unmounts the tree inside the test body and lets drift's zero-delay
/// stream-cancel timer fire before flutter_test checks for pending timers.
Future<void> _disposeTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('App redirects a signed-out rep to the login screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authRepositoryProvider.overrideWithValue(_LoggedOutAuthRepository()),
        ],
        child: const App(),
      ),
    );
    // The dealer screen must never flash while the session is being restored.
    for (var frame = 0; frame < 10; frame++) {
      expect(find.text('Dealers'), findsNothing);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
    expect(find.text('DealerConnect'), findsOneWidget);
    expect(find.text('Use demo credentials'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('a signed-out rep returns to the opened page after a failed '
      'and then a good login', (WidgetTester tester) async {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    tester.platformDispatcher.defaultRouteNameTestValue = '/reports';
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          erpApiProvider.overrideWithValue(
            FakeErpApi(settings: () => settings, delay: _noDelay),
          ),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('login-email')), 'x@y.z');
    await tester.enterText(find.byKey(const Key('login-password')), 'bad');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Invalid email or password'), findsOneWidget);
    expect(find.text('x@y.z'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-email')), 'x@y');
    await tester.pump();
    expect(find.text('Invalid email or password'), findsNothing);

    await tester.tap(find.byKey(const Key('login-demo-credentials')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('No orders this week'), findsOneWidget);

    await _disposeTree(tester);
  });

  testWidgets('signing in leaves /login for the dealers screen', (
    WidgetTester tester,
  ) async {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          erpApiProvider.overrideWithValue(
            FakeErpApi(settings: () => settings, delay: _noDelay),
          ),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login-demo-credentials')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Dealers'), findsOneWidget);
    expect(find.text('Use demo credentials'), findsNothing);

    await _disposeTree(tester);
  });
}
