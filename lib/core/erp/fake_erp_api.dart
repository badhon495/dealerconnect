import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../debug/debug_settings.dart';
import '../utils/money.dart';
import 'api_exception.dart';
import 'erp_api.dart';
import 'odata.dart';
import 'sap_fields.dart';
import 'seed/seed_dealers.dart';
import 'seed/seed_products.dart';

/// In-process stand-in for the SAP Gateway service described in [ErpApi].
///
/// It returns raw OData v2 envelopes so the app's DTO mappers see realistic
/// payloads, and it simulates the parts of a real backend the offline-sync
/// code must survive: latency, offline, random 5xx, credit-limit rejection and
/// "commit succeeded but the response timed out". State is in memory and lives
/// for the session only; [reset] restores the seed master data.
class FakeErpApi implements ErpApi {
  /// Creates the fake; [settings] is read on every call so the debug panel can
  /// change behaviour live. [delay] is injectable so tests never really wait.
  FakeErpApi({
    required this.settings,
    Random? random,
    Future<void> Function(Duration)? delay,
    this.firstOrderNumber = 80000001,
    this.ready,
  }) : _random = random ?? Random(),
       _delay = delay ?? Future<void>.delayed {
    reset();
  }

  /// Credentials shown on the login screen for the demo.
  static const String demoUsername = 'rep@demo.com';

  /// Password shown on the login screen for the demo.
  static const String demoPassword = 'demo1234';

  /// First sales document number handed out after [reset].
  final int firstOrderNumber;

  /// Read on every call so the debug panel's toggles apply without a restart.
  final DebugSettings Function() settings;

  /// Awaited before every call so persisted debug settings apply from the
  /// first request after a launch.
  final Future<void> Function()? ready;

  final Random _random;
  final Future<void> Function(Duration) _delay;

  late List<Map<String, Object?>> _dealers;
  late List<Map<String, Object?>> _products;

  /// `clientOrderId` -> `VBELN`; the idempotency ledger for orders.
  final Map<String, String> _orderNumbers = <String, String>{};
  final Map<String, String> _visitNumbers = <String, String>{};
  final Map<String, String> _paymentNumbers = <String, String>{};
  final Set<String> _validRefreshTokens = <String>{};

  late int _nextOrderNumber;
  int _nextVisitNumber = 1;
  int _nextPaymentNumber = 1;
  int _nextAccessTokenNumber = 1;

  /// Number of distinct sales orders created, regardless of retries.
  int get orderCount => _orderNumbers.length;

  /// Restores the seed dealers/products and clears all session state.
  void reset() {
    _dealers = _copy(seedDealers);
    _products = _copy(seedProducts);
    _orderNumbers.clear();
    _visitNumbers.clear();
    _paymentNumbers.clear();
    _validRefreshTokens.clear();
    _nextOrderNumber = firstOrderNumber;
    _nextVisitNumber = 1;
    _nextPaymentNumber = 1;
    _nextAccessTokenNumber = 1;
  }

  @override
  Future<Map<String, Object?>> fetchDealers() async {
    await _simulateCall();
    return wrapList(_copy(_dealers));
  }

  @override
  Future<Map<String, Object?>> fetchProducts() async {
    await _simulateCall();
    return wrapList(_copy(_products));
  }

  @override
  Future<Map<String, Object?>> submitOrder(
    Map<String, Object?> orderDto, {
    required String idempotencyKey,
  }) async {
    await _simulateCall();

    final existing = _orderNumbers[idempotencyKey];
    if (existing != null) {
      return wrapEntity(<String, Object?>{
        'VBELN': existing,
        'ZZCLIENT_ID': idempotencyKey,
      });
    }

    final dealer = _dealerById(orderDto['KUNNR']);
    if (dealer == null) {
      throw ApiException.business(
        code: 'UNKNOWN_DEALER',
        message: 'Unknown dealer: ${orderDto['KUNNR'] ?? '(missing KUNNR)'}',
      );
    }

    final total = _orderTotalPaisa(orderDto);
    final limit = parseSapAmountToPaisa(dealer['KLIMK']! as String);
    final outstanding = parseSapAmountToPaisa(dealer['SKFOR']! as String);
    if (outstanding + total > limit) {
      throw ApiException.business(
        code: 'CREDIT_LIMIT',
        message:
            'Order exceeds credit limit: available '
            '${formatPaisa(limit - outstanding)}, order ${formatPaisa(total)}',
      );
    }

    final vbeln = _nextOrderNumber.toString().padLeft(10, '0');
    _nextOrderNumber++;
    _orderNumbers[idempotencyKey] = vbeln;
    dealer['SKFOR'] = formatPaisaAsSapAmount(outstanding + total);
    _deductStock(orderDto['to_Items']! as List);

    // The order is committed at this point; the timeout only hides the reply.
    if (settings().timeoutAfterCommit) {
      throw ApiException.timeout();
    }

    return wrapEntity(<String, Object?>{
      'VBELN': vbeln,
      'ZZCLIENT_ID': idempotencyKey,
      'NETWR': formatPaisaAsSapAmount(total),
    });
  }

  @override
  Future<Map<String, Object?>> submitVisit(
    Map<String, Object?> visitDto, {
    required String idempotencyKey,
  }) async {
    await _simulateCall();

    final existing = _visitNumbers[idempotencyKey];
    if (existing != null) {
      return wrapEntity(<String, Object?>{
        'ZZVISIT_ID': existing,
        'ZZCLIENT_ID': idempotencyKey,
      });
    }

    final visitId = 'VISIT-${_nextVisitNumber.toString().padLeft(6, '0')}';
    _nextVisitNumber++;
    _visitNumbers[idempotencyKey] = visitId;
    return wrapEntity(<String, Object?>{
      'ZZVISIT_ID': visitId,
      'ZZCLIENT_ID': idempotencyKey,
      'KUNNR': visitDto['KUNNR'],
    });
  }

  @override
  Future<Map<String, Object?>> submitPayment(
    Map<String, Object?> paymentDto, {
    required String idempotencyKey,
  }) async {
    await _simulateCall();

    final existing = _paymentNumbers[idempotencyKey];
    if (existing != null) {
      return wrapEntity(<String, Object?>{
        'ZZPAY_ID': existing,
        'ZZCLIENT_ID': idempotencyKey,
      });
    }

    final dealer = _dealerById(paymentDto['KUNNR']);
    if (dealer == null) {
      throw ApiException.business(
        code: 'UNKNOWN_DEALER',
        message: 'Unknown dealer: ${paymentDto['KUNNR'] ?? '(missing KUNNR)'}',
      );
    }

    final amount = _parseSapAmount(paymentDto['WRBTR'], 'WRBTR');
    final outstanding = parseSapAmountToPaisa(dealer['SKFOR']! as String);
    final remaining = outstanding - amount;
    dealer['SKFOR'] = formatPaisaAsSapAmount(remaining < 0 ? 0 : remaining);

    final paymentId = 'PAY-${_nextPaymentNumber.toString().padLeft(6, '0')}';
    _nextPaymentNumber++;
    _paymentNumbers[idempotencyKey] = paymentId;
    return wrapEntity(<String, Object?>{
      'ZZPAY_ID': paymentId,
      'ZZCLIENT_ID': idempotencyKey,
      'WRBTR': formatPaisaAsSapAmount(amount),
    });
  }

  @override
  Future<Map<String, Object?>> login(String username, String password) async {
    await _simulateCall();

    if (username.trim() != demoUsername || password != demoPassword) {
      throw ApiException.unauthorized('Invalid email or password');
    }

    final refreshToken = 'demo-refresh-${_nextAccessTokenNumber++}';
    _validRefreshTokens.add(refreshToken);
    return wrapEntity(<String, Object?>{
      'access_token': _issueAccessToken(),
      'refresh_token': refreshToken,
      'expires_in': 3600,
    });
  }

  @override
  Future<Map<String, Object?>> refreshToken(String refreshToken) async {
    await _simulateCall();

    if (!_validRefreshTokens.contains(refreshToken)) {
      throw ApiException.unauthorized('Invalid or expired refresh token');
    }

    return wrapEntity(<String, Object?>{
      'access_token': _issueAccessToken(),
      'refresh_token': refreshToken,
      'expires_in': 3600,
    });
  }

  /// Simulates transport: latency first, then offline, then random 5xx.
  Future<void> _simulateCall() async {
    await ready?.call();
    final current = settings();
    final min = current.minLatencyMs < 0 ? 0 : current.minLatencyMs;
    final max = current.maxLatencyMs < min ? min : current.maxLatencyMs;
    final span = max - min;
    final latencyMs = min + (span == 0 ? 0 : _random.nextInt(span + 1));
    await _delay(Duration(milliseconds: latencyMs));

    if (!current.networkOnline) {
      throw ApiException.network();
    }
    if (current.failureRate > 0 && _random.nextDouble() < current.failureRate) {
      throw ApiException.server(503);
    }
  }

  /// Takes the ordered packs out of stock; a shortfall is a backorder, so the
  /// order is still accepted and stock stops at 0.
  void _deductStock(List<Object?> items) {
    for (final item in items.cast<Map<Object?, Object?>>()) {
      for (final product in _products) {
        if (product['MATNR'] == item['MATNR']) {
          final left =
              sapStock(product['LABST'])! - _parseQuantity(item['KWMENG']);
          product['LABST'] = '${left < 0 ? 0 : left}.000';
        }
      }
    }
  }

  int _orderTotalPaisa(Map<String, Object?> orderDto) {
    final items = orderDto['to_Items'];
    if (items is! List || items.isEmpty) {
      throw ApiException.business(
        code: 'INVALID_ORDER',
        message: 'Order must contain at least one line in "to_Items"',
      );
    }

    var total = 0;
    for (final item in items) {
      if (item is! Map) {
        throw ApiException.business(
          code: 'INVALID_ORDER',
          message: 'Order line is not an object: $item',
        );
      }
      final price = _parseSapAmount(item['NETPR'], 'NETPR');
      final quantity = _parseQuantity(item['KWMENG']);
      total += price * quantity;
    }
    return total;
  }

  int _parseSapAmount(Object? value, String field) {
    final raw = value?.toString();
    if (raw == null) {
      throw ApiException.business(
        code: 'INVALID_ORDER',
        message: 'Missing $field',
      );
    }
    try {
      return parseSapAmountToPaisa(raw);
    } on FormatException {
      throw ApiException.business(
        code: 'INVALID_ORDER',
        message: 'Invalid $field "$raw"',
      );
    }
  }

  int _parseQuantity(Object? value) {
    final raw = value?.toString().trim();
    // SAP sends quantities as decimal strings such as "3.000".
    final quantity = raw == null ? null : double.tryParse(raw);
    // Paint is sold in whole packs; rounding "0.4" to 0 would price a line at zero.
    if (quantity == null || quantity <= 0 || quantity != quantity.truncate()) {
      throw ApiException.business(
        code: 'INVALID_ORDER',
        message: 'Invalid KWMENG quantity "$value" in order line',
      );
    }
    return quantity.round();
  }

  Map<String, Object?>? _dealerById(Object? dealerId) {
    final key = dealerId?.toString();
    if (key == null) {
      return null;
    }
    for (final dealer in _dealers) {
      if (dealer['KUNNR'] == key) {
        return dealer;
      }
    }
    return null;
  }

  String _issueAccessToken() => 'demo-access-${_nextAccessTokenNumber++}';

  static List<Map<String, Object?>> _copy(List<Map<String, Object?>> records) {
    return records.map(Map<String, Object?>.from).toList();
  }
}

/// The app's [ErpApi]; reads debug settings on demand so toggles apply live.
final erpApiProvider = Provider<ErpApi>((ref) {
  return FakeErpApi(
    settings: () => ref.read(debugSettingsProvider),
    ready: () => ref.read(debugSettingsProvider.notifier).ready,
    // The fake forgets its state on reload while the device DB keeps old
    // orders; a time-based start keeps VBELNs from repeating across sessions.
    firstOrderNumber:
        80000000 + DateTime.now().millisecondsSinceEpoch ~/ 1000 % 9000000,
  );
});
