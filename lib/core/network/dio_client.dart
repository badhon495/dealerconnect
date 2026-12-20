import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/logger.dart';

/// Placeholder SAP Gateway root URL.
///
/// The demo never calls it: `FakeErpApi` answers in-process. It exists so a
/// real Gateway client (with [AuthInterceptor]) can be dropped in later by
/// changing this constant and the providers around it.
const String erpBaseUrl = 'https://erp.example.com/sap/opu/odata/sap/ZDC_SRV/';

/// Dio client for the real-Gateway path.
///
/// Requests are logged only in debug builds; production would attach the auth
/// interceptor here and keep the same OData base URL.
final Provider<Dio> dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: erpBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: const <String, Object?>{'Accept': 'application/json'},
    ),
  );
  if (kDebugMode) {
    dio.interceptors.add(
      LogInterceptor(logPrint: log, requestBody: true, responseBody: true),
    );
  }
  ref.onDispose(() => dio.close(force: true));
  return dio;
});
