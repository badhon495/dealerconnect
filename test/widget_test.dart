import 'package:dealerconnect/app/app.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/storage/token_storage.dart';
import 'package:dealerconnect/features/auth/data/auth_repository_impl.dart';
import 'package:dealerconnect/features/auth/domain/auth_repository.dart';
import 'package:dealerconnect/features/auth/domain/auth_session.dart';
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

void main() {
  testWidgets('App redirects a signed-out rep to the login screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_LoggedOutAuthRepository()),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('DealerConnect'), findsOneWidget);
    expect(find.text('Use demo credentials'), findsOneWidget);
  });

  testWidgets('signing in leaves /login for the dealers screen', (
    WidgetTester tester,
  ) async {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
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
  });
}
