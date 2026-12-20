import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/auth_repository_impl.dart';
import '../domain/auth_session.dart';

/// Holds the signed-in session for the whole app.
///
/// [build] restores the stored session, so the router can decide between
/// `/login` and `/dealers` on the very first frame. `login` and `logout` update
/// the state; the router listens to it through a refresh notifier.
class AuthController extends AsyncNotifier<AuthSession?> {
  @override
  Future<AuthSession?> build() {
    return ref.read(authRepositoryProvider).restore();
  }

  /// Signs in and publishes the session; rethrows so the form can show why it
  /// failed (wrong password, offline) while the state records the error too.
  Future<void> login(String username, String password) async {
    state = const AsyncValue<AuthSession?>.loading();
    try {
      final session = await ref
          .read(authRepositoryProvider)
          .login(username, password);
      state = AsyncValue<AuthSession?>.data(session);
    } catch (error, stackTrace) {
      state = AsyncValue<AuthSession?>.error(error, stackTrace);
      rethrow;
    }
  }

  /// Clears the stored tokens and publishes "logged out".
  Future<void> logout() async {
    try {
      await ref.read(authRepositoryProvider).logout();
    } finally {
      state = const AsyncValue<AuthSession?>.data(null);
    }
  }
}

/// The app's single source of truth for "am I signed in?".
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthSession?>(AuthController.new);
