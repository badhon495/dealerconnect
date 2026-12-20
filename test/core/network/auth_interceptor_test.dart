import 'dart:async';
import 'dart:typed_data';

import 'package:dealerconnect/core/network/auth_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Adapter that answers requests in-process so the 401/refresh/retry cycle can
/// be tested without a server, exactly like a real Gateway would answer.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this._respond);

  final FutureOr<ResponseBody> Function(RequestOptions options) _respond;

  /// Every request that reached the "network", in order.
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int statusCode, String body) {
  return ResponseBody.fromString(
    body,
    statusCode,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

void main() {
  test(
    'concurrent 401s share one refresh and all three requests succeed',
    () async {
      var refreshCalls = 0;
      var expiredCalls = 0;
      var token = 'stale-token';
      final adapter = _FakeAdapter((options) {
        final authorized =
            options.headers['Authorization'] == 'Bearer fresh-token';
        return authorized
            ? _json(200, '{"d":{"ok":true}}')
            : _json(401, '{"error":{"code":"TOKEN_EXPIRED"}}');
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/sap/opu/odata'));
      dio.httpClientAdapter = adapter;
      final interceptor = AuthInterceptor(
        readAccessToken: () async => token,
        refreshAccessToken: () async {
          refreshCalls++;
          // Real refresh calls are slow; the delay guarantees the other two
          // requests hit their 401 while the refresh is still in flight.
          await Future<void>.delayed(const Duration(milliseconds: 20));
          token = 'fresh-token';
          return token;
        },
        onSessionExpired: () => expiredCalls++,
      )..attach(dio);
      dio.interceptors.add(interceptor);

      final responses = await Future.wait(<Future<Response<dynamic>>>[
        dio.get<dynamic>('/DealerSet'),
        dio.get<dynamic>('/ProductSet'),
        dio.get<dynamic>('/SalesOrderSet'),
      ]);

      expect(
        responses.map((response) => response.statusCode),
        everyElement(200),
      );
      expect(refreshCalls, 1);
      expect(expiredCalls, 0);
      // Three original calls plus one replay each, all with the fresh token.
      expect(adapter.requests, hasLength(6));
    },
  );

  test('refresh failure calls onSessionExpired and surfaces the 401', () async {
    var refreshCalls = 0;
    var expiredCalls = 0;
    final adapter = _FakeAdapter((_) => _json(401, '{"error":"expired"}'));
    final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/sap/opu/odata'));
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        readAccessToken: () async => 'stale-token',
        refreshAccessToken: () async {
          refreshCalls++;
          return null;
        },
        onSessionExpired: () => expiredCalls++,
      )..attach(dio),
    );

    await expectLater(
      dio.get<dynamic>('/DealerSet'),
      throwsA(
        isA<DioException>().having(
          (error) => error.response?.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
    expect(refreshCalls, 1);
    expect(expiredCalls, 1);
  });

  test('a replayed request is not retried again on a second 401', () async {
    var refreshCalls = 0;
    final adapter = _FakeAdapter((_) => _json(401, '{"error":"expired"}'));
    final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/sap/opu/odata'));
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        readAccessToken: () async => 'stale-token',
        refreshAccessToken: () async {
          refreshCalls++;
          return 'fresh-token';
        },
        onSessionExpired: () {},
      )..attach(dio),
    );

    await expectLater(
      dio.get<dynamic>('/DealerSet'),
      throwsA(isA<DioException>()),
    );

    expect(refreshCalls, 1);
    expect(adapter.requests, hasLength(2));
  });

  test('requests are sent with the bearer token', () async {
    final adapter = _FakeAdapter((_) => _json(200, '{"d":{"ok":true}}'));
    final dio = Dio(BaseOptions(baseUrl: 'https://erp.test/sap/opu/odata'));
    dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        readAccessToken: () async => 'demo-token',
        refreshAccessToken: () async => 'unused',
        onSessionExpired: () {},
      )..attach(dio),
    );

    await dio.get<dynamic>('/DealerSet');

    expect(
      adapter.requests.single.headers['Authorization'],
      'Bearer demo-token',
    );
  });
}
