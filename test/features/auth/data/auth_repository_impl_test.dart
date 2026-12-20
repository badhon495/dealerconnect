import 'dart:math';

import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/storage/token_storage.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/auth/data/auth_repository_impl.dart';
import 'package:dealerconnect/features/auth/domain/auth_session.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _noDelay(Duration _) async {}

class _FixedClock implements Clock {
  _FixedClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration duration) => _now = _now.add(duration);
}

void main() {
  late FakeErpApi erpApi;
  late InMemoryTokenStorage storage;
  late _FixedClock clock;
  late AuthRepositoryImpl repository;

  setUp(() {
    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    erpApi = FakeErpApi(
      settings: () => settings,
      random: Random(1),
      delay: _noDelay,
    );
    storage = InMemoryTokenStorage();
    clock = _FixedClock(DateTime.utc(2026, 12, 20, 9));
    repository = AuthRepositoryImpl(
      erpApi: erpApi,
      storage: storage,
      clock: clock,
    );
  });

  test('login stores the tokens and returns a session', () async {
    final session = await repository.login(
      FakeErpApi.demoUsername,
      FakeErpApi.demoPassword,
    );

    expect(session.accessToken, isNotEmpty);
    expect(session.refreshToken, isNotEmpty);
    expect(session.expiresAt, clock.now().add(const Duration(hours: 1)));
    expect(await storage.read(), isNotNull);

    final restored = await AuthRepositoryImpl(
      erpApi: erpApi,
      storage: storage,
      clock: clock,
    ).restore();
    expect(restored?.accessToken, session.accessToken);
    expect(restored?.refreshToken, session.refreshToken);
  });

  test('login with bad credentials throws and stores nothing', () async {
    await expectLater(
      repository.login(FakeErpApi.demoUsername, 'wrong-password'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(await storage.read(), isNull);
  });

  test('restore returns null when no session is stored', () async {
    expect(await repository.restore(), isNull);
  });

  test('restore keeps an expired session so the app opens offline', () async {
    final session = await repository.login(
      FakeErpApi.demoUsername,
      FakeErpApi.demoPassword,
    );
    clock.advance(const Duration(hours: 2));

    final restored = await repository.restore();
    expect(restored?.refreshToken, session.refreshToken);
    expect(await storage.read(), isNotNull);
  });

  test('restore drops an unreadable payload', () async {
    await storage.write('not json');

    expect(await repository.restore(), isNull);
    expect(await storage.read(), isNull);
  });

  test(
    'refresh exchanges the stored refresh token for a new access token',
    () async {
      final first = await repository.login(
        FakeErpApi.demoUsername,
        FakeErpApi.demoPassword,
      );

      final refreshed = await repository.refresh();

      expect(refreshed.accessToken, isNot(first.accessToken));
      expect(refreshed.refreshToken, first.refreshToken);
      final restored = await repository.restore();
      expect(restored?.accessToken, refreshed.accessToken);
    },
  );

  test(
    'refresh without a stored session throws UnauthorizedException',
    () async {
      await expectLater(
        repository.refresh(),
        throwsA(isA<UnauthorizedException>()),
      );
    },
  );

  test('logout clears the stored session', () async {
    await repository.login(FakeErpApi.demoUsername, FakeErpApi.demoPassword);

    await repository.logout();

    expect(await storage.read(), isNull);
    expect(await repository.restore(), isNull);
  });

  test('AuthSession reports expiry relative to a clock', () {
    final session = AuthSession(
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: DateTime.utc(2026, 12, 20, 10),
    );

    expect(session.isExpiredAt(DateTime.utc(2026, 12, 20, 9)), isFalse);
    expect(session.isExpiredAt(DateTime.utc(2026, 12, 20, 10)), isTrue);
  });
}
