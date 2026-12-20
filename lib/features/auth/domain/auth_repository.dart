import 'auth_session.dart';

/// Boundary between the app and the ERP's authentication service.
///
/// Implementations persist the session so the rep stays signed in across
/// launches, and refresh tokens before they expire. Failures surface as
/// `ApiException` (`UnauthorizedException` for wrong credentials or a rejected
/// refresh token, `NetworkException` when the device is offline).
abstract class AuthRepository {
  /// Authenticates with [username] and [password] and stores the new session.
  Future<AuthSession> login(String username, String password);

  /// Reads the stored session; `null` when none exists or it has expired.
  Future<AuthSession?> restore();

  /// Exchanges the stored refresh token for fresh tokens and stores them.
  Future<AuthSession> refresh();

  /// Clears the stored session.
  Future<void> logout();
}
