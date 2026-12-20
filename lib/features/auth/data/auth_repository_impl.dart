import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/erp/api_exception.dart';
import '../../../core/erp/erp_api.dart';
import '../../../core/erp/fake_erp_api.dart';
import '../../../core/erp/odata.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/utils/clock.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_session.dart';

/// [AuthRepository] backed by the ERP's token endpoints and a [TokenStorage].
///
/// Login/refresh responses are OData envelopes (`{"d": {...}}`) exactly like a
/// real Gateway token call, so the field mapping stays explicit here instead of
/// leaking `access_token`/`expires_in` into the domain model.
class AuthRepositoryImpl implements AuthRepository {
  /// Creates the repository; all three collaborators are injectable for tests.
  AuthRepositoryImpl({
    required this.erpApi,
    required this.storage,
    required this.clock,
  });

  /// Token endpoints (fake in the demo, a Gateway client in production).
  final ErpApi erpApi;

  /// Where the session is persisted between launches.
  final TokenStorage storage;

  /// Source of "now" for token expiry; injectable so tests stay deterministic.
  final Clock clock;

  @override
  Future<AuthSession> login(String username, String password) async {
    final entity = unwrapEntity(await erpApi.login(username, password));
    final session = _sessionFrom(entity);
    await storage.write(_encodeSession(session));
    return session;
  }

  @override
  Future<AuthSession?> restore() async {
    final raw = await storage.read();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final session = _decodeSession(raw);
    if (session == null) {
      // Corrupt payload from an older build: drop it so login can start clean.
      await storage.clear();
      return null;
    }
    // An expired access token is kept on purpose: the rep must be able to
    // open the app offline and keep taking orders; the token is refreshed on
    // the next online call (see AuthInterceptor).
    return session;
  }

  @override
  Future<AuthSession> refresh() async {
    final raw = await storage.read();
    final stored = raw == null || raw.isEmpty ? null : _decodeSession(raw);
    if (stored == null) {
      throw ApiException.unauthorized('No stored session to refresh');
    }
    final entity = unwrapEntity(await erpApi.refreshToken(stored.refreshToken));
    final session = _sessionFrom(
      entity,
      fallbackRefreshToken: stored.refreshToken,
    );
    await storage.write(_encodeSession(session));
    return session;
  }

  @override
  Future<void> logout() => storage.clear();

  AuthSession _sessionFrom(
    Map<String, Object?> entity, {
    String? fallbackRefreshToken,
  }) {
    final accessToken = _requiredText(entity['access_token'], 'access_token');
    final refreshToken =
        _optionalText(entity['refresh_token']) ?? fallbackRefreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw FormatException(
        'Token response is missing "refresh_token": $entity',
      );
    }
    final expiresIn = _expiresInSeconds(entity['expires_in']);
    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: clock.now().add(Duration(seconds: expiresIn)),
    );
  }

  String _encodeSession(AuthSession session) {
    return jsonEncode(<String, Object?>{
      'accessToken': session.accessToken,
      'refreshToken': session.refreshToken,
      'expiresAt': session.expiresAt.toUtc().toIso8601String(),
    });
  }

  AuthSession? _decodeSession(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final accessToken = _optionalText(decoded['accessToken']);
      final refreshToken = _optionalText(decoded['refreshToken']);
      final expiresAt = decoded['expiresAt'];
      final parsedExpiry = expiresAt is String
          ? DateTime.tryParse(expiresAt)
          : null;
      if (accessToken == null || refreshToken == null || parsedExpiry == null) {
        return null;
      }
      return AuthSession(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: parsedExpiry.toUtc(),
      );
    } on FormatException {
      return null;
    }
  }
}

/// OAuth-style `expires_in` values may arrive as numbers or SAP decimal strings.
int _expiresInSeconds(Object? value) {
  final parsed = switch (value) {
    int seconds => seconds,
    num seconds => seconds.round(),
    String seconds => int.tryParse(seconds.trim()),
    _ => null,
  };
  return parsed == null || parsed <= 0 ? 3600 : parsed;
}

String _requiredText(Object? value, String field) {
  final text = _optionalText(value);
  if (text == null) {
    throw FormatException('Token response is missing "$field"');
  }
  return text;
}

String? _optionalText(Object? value) {
  if (value is! String) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// The app's [AuthRepository]; swap the ERP or storage provider in tests.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    erpApi: ref.watch(erpApiProvider),
    storage: ref.watch(tokenStorageProvider),
    clock: ref.watch(clockProvider),
  );
});
