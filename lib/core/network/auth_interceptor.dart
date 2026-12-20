import 'package:dio/dio.dart';

import '../utils/logger.dart';

/// Request flag set on the single replay after a token refresh, so a second
/// 401 cannot start an endless retry loop.
const String _retriedKey = 'auth_interceptor_retried';

/// Attaches the bearer token and recovers from HTTP 401 by refreshing once.
///
/// The app's demo ERP (`FakeErpApi`) runs in-process, so no Dio request is made
/// during the demo; this is the interceptor a real SAP Gateway client would
/// use. It is exercised in tests through a fake [HttpClientAdapter], which is
/// how a real Gateway's 401/refresh/retry cycle is simulated without a server.
class AuthInterceptor extends Interceptor {
  /// Creates the interceptor from callbacks so it stays independent of the
  /// auth feature: [readAccessToken] returns the current token,
  /// [refreshAccessToken] performs the refresh and returns the new token (or
  /// `null` when the session is gone), and [onSessionExpired] is called once
  /// when refreshing fails so the app can route back to the login screen.
  AuthInterceptor({
    required this.readAccessToken,
    required this.refreshAccessToken,
    required this.onSessionExpired,
  });

  /// Returns the current access token, or `null` when signed out.
  final Future<String?> Function() readAccessToken;

  /// Refreshes the session and returns the new access token, or `null` when
  /// the refresh token was rejected.
  final Future<String?> Function() refreshAccessToken;

  /// Called once when a refresh fails, so the app can return to login.
  final void Function() onSessionExpired;

  Dio? _dio;
  Future<String?>? _refreshing;

  /// Gives the interceptor the client it should use to replay requests.
  void attach(Dio dio) => _dio = dio;

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // A replay already carries the refreshed token; re-reading could race a
    // logout that happened while the retry was queued.
    if (options.extra[_retriedKey] != true) {
      final token = await readAccessToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;
    if (err.response?.statusCode != 401 || alreadyRetried) {
      handler.next(err);
      return;
    }

    final token = await _refreshShared();
    final dio = _dio;
    if (token == null || dio == null) {
      handler.next(err);
      return;
    }

    final retry = err.requestOptions
      ..extra[_retriedKey] = true
      ..headers['Authorization'] = 'Bearer $token';
    try {
      final response = await dio.fetch<dynamic>(retry);
      handler.resolve(response);
    } on DioException catch (retryError) {
      handler.next(retryError);
    }
  }

  /// Returns the new access token, sharing one refresh across concurrent 401s.
  Future<String?> _refreshShared() {
    final inFlight = _refreshing;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _refreshOnce();
    _refreshing = future;
    future.whenComplete(() {
      if (identical(_refreshing, future)) {
        _refreshing = null;
      }
    });
    return future;
  }

  Future<String?> _refreshOnce() async {
    try {
      final token = await refreshAccessToken();
      if (token == null || token.isEmpty) {
        onSessionExpired();
        return null;
      }
      return token;
    } catch (error) {
      log('Token refresh failed: $error');
      onSessionExpired();
      return null;
    }
  }
}
