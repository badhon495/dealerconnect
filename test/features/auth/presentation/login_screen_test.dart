import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/features/auth/data/auth_repository_impl.dart';
import 'package:dealerconnect/features/auth/domain/auth_repository.dart';
import 'package:dealerconnect/features/auth/domain/auth_session.dart';
import 'package:dealerconnect/features/auth/presentation/login_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StubAuthRepository implements AuthRepository {
  _StubAuthRepository({this.loginError});

  final Object? loginError;

  @override
  Future<AuthSession?> restore() async => null;

  @override
  Future<AuthSession> login(String username, String password) async {
    final error = loginError;
    if (error != null) {
      throw error;
    }
    return AuthSession(
      accessToken: 'token',
      refreshToken: 'refresh',
      expiresAt: DateTime.utc(2026, 12, 20, 10),
    );
  }

  @override
  Future<AuthSession> refresh() {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}
}

Widget _wrap(AuthRepository repository) {
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repository)],
    child: const MaterialApp(home: LoginScreen()),
  );
}

void main() {
  testWidgets('LoginScreen prints the demo credentials', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrap(_StubAuthRepository()));

    expect(find.text('rep@demo.com / demo1234'), findsOneWidget);
    expect(find.text('Use demo credentials'), findsOneWidget);
  });

  testWidgets('"Use demo credentials" fills both fields', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_wrap(_StubAuthRepository()));

    await tester.tap(find.byKey(const Key('login-demo-credentials')));
    await tester.pump();

    final emailField = tester.widget<TextFormField>(
      find.byKey(const Key('login-email')),
    );
    final passwordField = tester.widget<TextFormField>(
      find.byKey(const Key('login-password')),
    );
    expect(emailField.controller?.text, 'rep@demo.com');
    expect(passwordField.controller?.text, 'demo1234');
  });

  testWidgets('wrong credentials show the repository error message', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        _StubAuthRepository(
          loginError: const UnauthorizedException('Invalid email or password'),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'rep@demo.com',
    );
    await tester.enterText(find.byKey(const Key('login-password')), 'nope');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('offline sign-in shows a network message', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _wrap(_StubAuthRepository(loginError: ApiException.network())),
    );

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'rep@demo.com',
    );
    await tester.enterText(find.byKey(const Key('login-password')), 'demo1234');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('No network connection. Check your internet and try again.'),
      findsOneWidget,
    );
  });
}
