/// Base sealed error type thrown by [ErpApi] implementations.
///
/// Sealed so the sync engine can exhaustively classify failures: network,
/// timeout and 5xx are retryable; business rejections are terminal.
sealed class ApiException implements Exception {
  const ApiException();

  /// Connectivity failure before a response was received.
  factory ApiException.network([String message = 'Network unavailable']) {
    return NetworkException(message);
  }

  /// Request timed out (including the mocked "timeout after commit" case).
  factory ApiException.timeout([String message = 'Request timed out']) {
    return ApiTimeoutException(message);
  }

  /// ERP answered with a 5xx status or an unexpected server error.
  factory ApiException.server(
    int statusCode, [
    String message = 'Server error',
  ]) {
    return ServerException(statusCode, message);
  }

  /// ERP rejected the request for a business reason (e.g. credit limit).
  factory ApiException.business({
    required String code,
    required String message,
  }) {
    return BusinessException(code: code, message: message);
  }

  /// Credentials or token were rejected (HTTP 401).
  factory ApiException.unauthorized([String message = 'Unauthorized']) {
    return UnauthorizedException(message);
  }
}

/// Thrown when the device is offline or the connection fails.
final class NetworkException extends ApiException {
  const NetworkException(this.message);

  final String message;

  @override
  String toString() => 'NetworkException: $message';
}

/// Thrown when a request does not complete within its timeout.
///
/// Named `ApiTimeoutException` so it does not clash with `dart:async`'s
/// `TimeoutException`.
final class ApiTimeoutException extends ApiException {
  const ApiTimeoutException(this.message);

  final String message;

  @override
  String toString() => 'ApiTimeoutException: $message';
}

/// Thrown when the ERP returns an HTTP 5xx (or other server-side) failure.
final class ServerException extends ApiException {
  const ServerException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ServerException($statusCode): $message';
}

/// Thrown when SAP OData returns a business error envelope.
final class BusinessException extends ApiException {
  const BusinessException({required this.code, required this.message});

  /// SAP error code, e.g. `CREDIT_LIMIT`.
  final String code;

  /// Human-readable reason shown to the user.
  final String message;

  @override
  String toString() => 'BusinessException($code): $message';
}

/// Thrown when authentication fails or the session token is missing/expired.
final class UnauthorizedException extends ApiException {
  const UnauthorizedException(this.message);

  final String message;

  @override
  String toString() => 'UnauthorizedException: $message';
}
