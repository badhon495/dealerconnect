import 'dart:math';

import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/odata.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _noDelay(Duration _) async {}

Map<String, Object?> _orderDto({
  String dealerId = '0000100024',
  String clientId = 'client-1',
  String quantity = '3',
}) {
  return <String, Object?>{
    'KUNNR': dealerId,
    'ZZCLIENT_ID': clientId,
    'to_Items': <Map<String, Object?>>[
      <String, Object?>{
        'MATNR': 'DC-EXT-004',
        'KWMENG': quantity,
        'NETPR': '1580.00',
      },
    ],
  };
}

Map<String, Object?> _paymentDto({
  String dealerId = '0000100024',
  String amount = '5000.00',
}) {
  return <String, Object?>{
    'KUNNR': dealerId,
    'ZZCLIENT_ID': 'payment-client',
    'WRBTR': amount,
  };
}

Map<String, Object?> _dealer(Map<String, Object?> payload, String id) {
  return unwrapList(payload).firstWhere((dealer) => dealer['KUNNR'] == id);
}

void main() {
  late DebugSettings settings;
  late FakeErpApi api;

  setUp(() {
    settings = const DebugSettings();
    api = FakeErpApi(
      settings: () => settings,
      random: Random(42),
      delay: _noDelay,
    );
  });

  group('submitOrder idempotency', () {
    test('resubmitting the same key returns the same VBELN once', () async {
      final first = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-1'),
      );
      final second = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-1'),
      );

      expect(first['VBELN'], '0080000001');
      expect(first['ZZCLIENT_ID'], 'order-1');
      expect(first['NETWR'], '4740.00');
      expect(second['VBELN'], first['VBELN']);
      expect(api.orderCount, 1);

      final dealer = _dealer(await api.fetchDealers(), '0000100024');
      expect(dealer['SKFOR'], '214740.00');
    });

    test('different keys create distinct orders', () async {
      final first = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-1'),
      );
      final second = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-2'),
      );

      expect(first['VBELN'], '0080000001');
      expect(second['VBELN'], '0080000002');
      expect(api.orderCount, 2);
    });

    test('timeout after commit still leaves exactly one order', () async {
      settings = const DebugSettings(timeoutAfterCommit: true);

      await expectLater(
        api.submitOrder(_orderDto(), idempotencyKey: 'order-timeout'),
        throwsA(isA<ApiTimeoutException>()),
      );
      expect(api.orderCount, 1);

      settings = const DebugSettings();
      final retried = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-timeout'),
      );

      expect(retried['VBELN'], '0080000001');
      expect(api.orderCount, 1);
      final dealer = _dealer(await api.fetchDealers(), '0000100024');
      expect(dealer['SKFOR'], '214740.00');
    });
  });

  group('submitOrder stock', () {
    Future<Object?> stock() async =>
        unwrapList(await api.fetchProducts())
            .firstWhere((product) => product['MATNR'] == 'DC-EXT-004')['LABST'];

    test('a replayed order takes stock only once', () async {
      expect(await stock(), '180.000');
      settings = const DebugSettings(timeoutAfterCommit: true);
      await expectLater(
        api.submitOrder(_orderDto(), idempotencyKey: 'stock-1'),
        throwsA(isA<ApiException>()),
      );
      settings = const DebugSettings();
      await api.submitOrder(_orderDto(), idempotencyKey: 'stock-1');

      expect(await stock(), '177.000');
    });

    test('a rejected order leaves stock alone', () async {
      await expectLater(
        api.submitOrder(
          _orderDto(dealerId: '0000100023', quantity: '10'),
          idempotencyKey: 'stock-2',
        ),
        throwsA(isA<ApiException>()),
      );

      expect(await stock(), '180.000');
    });

    test('an order above stock is accepted and stock stops at 0', () async {
      await api.submitOrder(
        _orderDto(quantity: '200'),
        idempotencyKey: 'stock-3',
      );

      expect(await stock(), '0.000');
    });
  });

  group('submitOrder validation', () {
    test(
      'rejects an order above the credit limit and keeps the balance',
      () async {
        // Dealer 0000100023 has ৳12,500 available; 10 x ৳1,580 = ৳15,800.
        await expectLater(
          api.submitOrder(
            _orderDto(dealerId: '0000100023', quantity: '10'),
            idempotencyKey: 'order-credit',
          ),
          throwsA(
            isA<BusinessException>()
                .having((e) => e.code, 'code', 'CREDIT_LIMIT')
                .having((e) => e.message, 'message', contains('৳12,500.00'))
                .having((e) => e.message, 'message', contains('৳15,800.00')),
          ),
        );

        expect(api.orderCount, 0);
        final dealer = _dealer(await api.fetchDealers(), '0000100023');
        expect(dealer['SKFOR'], '487500.00');
      },
    );

    test('rejects an unknown dealer', () async {
      await expectLater(
        api.submitOrder(
          _orderDto(dealerId: '0000999999'),
          idempotencyKey: 'order-unknown',
        ),
        throwsA(
          isA<BusinessException>().having(
            (e) => e.code,
            'code',
            'UNKNOWN_DEALER',
          ),
        ),
      );
      expect(api.orderCount, 0);
    });

    test(
      'accepts SAP decimal quantities but rejects fractional packs',
      () async {
        await api.submitOrder(
          _orderDto(quantity: '2.000'),
          idempotencyKey: 'q1',
        );
        for (final bad in ['0.4', '2.5', '0', 'x']) {
          await expectLater(
            api.submitOrder(_orderDto(quantity: bad), idempotencyKey: 'q-$bad'),
            throwsA(
              isA<BusinessException>().having(
                (e) => e.code,
                'code',
                'INVALID_ORDER',
              ),
            ),
          );
        }
        expect(api.orderCount, 1);
      },
    );
  });

  group('submitPayment', () {
    test('reduces the dealer balance and is idempotent', () async {
      final first = unwrapEntity(
        await api.submitPayment(_paymentDto(), idempotencyKey: 'pay-1'),
      );
      expect(first['ZZPAY_ID'], 'PAY-000001');
      expect(
        _dealer(await api.fetchDealers(), '0000100024')['SKFOR'],
        '205000.00',
      );

      final replay = unwrapEntity(
        await api.submitPayment(_paymentDto(), idempotencyKey: 'pay-1'),
      );
      expect(replay['ZZPAY_ID'], 'PAY-000001');
      expect(
        _dealer(await api.fetchDealers(), '0000100024')['SKFOR'],
        '205000.00',
      );
    });

    test('never drives the balance below zero', () async {
      await api.submitPayment(
        _paymentDto(amount: '999999.00'),
        idempotencyKey: 'pay-over',
      );

      expect(_dealer(await api.fetchDealers(), '0000100024')['SKFOR'], '0.00');
    });
  });

  group('submitVisit', () {
    test('assigns sequential ids and is idempotent', () async {
      final dto = <String, Object?>{'KUNNR': '0000100024', 'ZZCLIENT_ID': 'v1'};
      final first = unwrapEntity(
        await api.submitVisit(dto, idempotencyKey: 'visit-1'),
      );
      final second = unwrapEntity(
        await api.submitVisit(dto, idempotencyKey: 'visit-1'),
      );

      expect(first['ZZVISIT_ID'], 'VISIT-000001');
      expect(second['ZZVISIT_ID'], 'VISIT-000001');
    });
  });

  group('transport simulation', () {
    test('offline throws NetworkException for every call', () async {
      settings = const DebugSettings(networkOnline: false);

      await expectLater(api.fetchDealers(), throwsA(isA<NetworkException>()));
      await expectLater(
        api.submitOrder(_orderDto(), idempotencyKey: 'order-offline'),
        throwsA(isA<NetworkException>()),
      );
      expect(api.orderCount, 0);
    });

    test('failure rate 1.0 throws ServerException with status 503', () async {
      settings = const DebugSettings(failureRate: 1);

      await expectLater(
        api.fetchProducts(),
        throwsA(
          isA<ServerException>().having((e) => e.statusCode, 'statusCode', 503),
        ),
      );
    });

    test('latency stays inside the configured window', () async {
      final delays = <Duration>[];
      final slowApi = FakeErpApi(
        settings: () => const DebugSettings(minLatencyMs: 50, maxLatencyMs: 60),
        random: Random(7),
        delay: (duration) async => delays.add(duration),
      );

      await slowApi.fetchDealers();
      await slowApi.fetchDealers();

      expect(delays, hasLength(2));
      for (final delay in delays) {
        expect(delay.inMilliseconds, inInclusiveRange(50, 60));
      }
    });
  });

  group('auth', () {
    test('login returns tokens for the demo credentials', () async {
      final result = unwrapEntity(await api.login('rep@demo.com', 'demo1234'));

      expect(result['access_token'], isA<String>());
      expect(result['refresh_token'], isA<String>());
      expect(result['expires_in'], 3600);

      final refreshed = unwrapEntity(
        await api.refreshToken(result['refresh_token']! as String),
      );
      expect(refreshed['access_token'], isNot(result['access_token']));
      expect(refreshed['expires_in'], 3600);
    });

    test('rejects bad credentials and unknown refresh tokens', () async {
      await expectLater(
        api.login('rep@demo.com', 'wrong-password'),
        throwsA(isA<UnauthorizedException>()),
      );
      await expectLater(
        api.refreshToken('not-a-token'),
        throwsA(isA<UnauthorizedException>()),
      );
    });
  });

  group('reset', () {
    test('restores seed balances and numbering', () async {
      await api.submitOrder(_orderDto(), idempotencyKey: 'order-reset');
      expect(api.orderCount, 1);

      api.reset();

      expect(api.orderCount, 0);
      expect(
        _dealer(await api.fetchDealers(), '0000100024')['SKFOR'],
        '210000.00',
      );
      final afterReset = unwrapEntity(
        await api.submitOrder(_orderDto(), idempotencyKey: 'order-reset'),
      );
      expect(afterReset['VBELN'], '0080000001');
    });
  });

  group('master data', () {
    test('returns copies so callers cannot mutate the session state', () async {
      final dealers = unwrapList(await api.fetchDealers());
      dealers.first['SKFOR'] = '999999.00';

      final fresh = _dealer(await api.fetchDealers(), '0000100023');
      expect(fresh['SKFOR'], '487500.00');
    });
  });
}
