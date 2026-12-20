import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the serialized auth session between app launches.
///
/// The payload is an opaque string here so this generic storage does not need
/// to know about the auth feature's domain model.
abstract class TokenStorage {
  /// Returns the stored payload, or `null` when nothing is stored.
  Future<String?> read();

  /// Overwrites the stored payload.
  Future<void> write(String payload);

  /// Removes the stored payload.
  Future<void> clear();
}

/// Stores tokens in the platform keystore/Keychain via `flutter_secure_storage`.
///
/// Only used on native platforms; on web the plugin's localStorage backend is
/// not secure enough for tokens, so [tokenStorageProvider] selects
/// [InMemoryTokenStorage] instead.
class SecureTokenStorage implements TokenStorage {
  /// Creates a storage backed by [FlutterSecureStorage].
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'auth_session';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String payload) {
    return _storage.write(key: _key, value: payload);
  }

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// Keeps the session only for the lifetime of the process.
///
/// Used on web (no secure storage) and in tests. A page reload signs the rep
/// out — acceptable for the hosted demo, which has the credentials on screen.
class InMemoryTokenStorage implements TokenStorage {
  String? _payload;

  @override
  Future<String?> read() async => _payload;

  @override
  Future<void> write(String payload) async {
    _payload = payload;
  }

  @override
  Future<void> clear() async {
    _payload = null;
  }
}

/// Web gets in-memory storage because `flutter_secure_storage` cannot protect
/// tokens there; Android uses the platform keystore.
final tokenStorageProvider = Provider<TokenStorage>((ref) {
  return kIsWeb ? InMemoryTokenStorage() : SecureTokenStorage();
});
