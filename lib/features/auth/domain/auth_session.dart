/// Tokens for a signed-in sales rep.
///
/// The domain only knows about the *meaning* of the tokens; the OAuth-style
/// field names (`access_token`, `refresh_token`, `expires_in`) stay in the
/// data layer where [ErpApi.login]/[ErpApi.refreshToken] responses are parsed.
class AuthSession {
  /// Creates a session from already-resolved token values.
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  /// Bearer token sent on ERP requests.
  final String accessToken;

  /// Long-lived token used to obtain a new access token after a 401.
  final String refreshToken;

  /// Instant (UTC) after which [accessToken] should no longer be trusted.
  final DateTime expiresAt;

  /// Whether the access token has expired at [now].
  bool isExpiredAt(DateTime now) => !now.isBefore(expiresAt);

  @override
  String toString() =>
      'AuthSession(accessToken: $accessToken, expiresAt: $expiresAt)';
}
