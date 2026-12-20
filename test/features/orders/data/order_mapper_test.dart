import 'dart:math';

import 'package:dealerconnect/core/db/app_database.dart' as db;
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/erp/odata.dart';
import 'package:dealerconnect/features/orders/data/order_mapper.dart';
import 'package:dealerconnect/features/orders/domain/order.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _noDelay(Duration _) async {}

final DateTime _at = DateTime.utc(2026, 12, 20, 9, 15);
final DateTime _later = DateTime.utc(2026, 12, 20, 9, 20);

const OrderLine _emulsionLine = OrderLine(
  sku: 'DC-EXT-004',
  productName: 'MonsoonShield Exterior Emulsion 4L',
  quantity: 3,
  unitPricePaisa: 158000,
  lineTotalPaisa: 474000,
);

const OrderLine _puttyLine = OrderLine(
  sku: 'DC-PUT-005',
  productName: 'SmoothFinish Wall Putty 5KG',
  quantity: 10,
  unitPricePaisa: 24000,
  lineTotalPaisa: 240000,
);

Order _order({
  String clientOrderId = 'client-1',
  String dealerId = '0000100024',
  OrderStatus status = OrderStatus.pending,
  List<OrderLine> lines = const <OrderLine>[_emulsionLine],
  int totalPaisa = 474000,
  String? erpOrderNumber,
}) {
  return Order(
    clientOrderId: clientOrderId,
    dealerId: dealerId,
    status: status,
    lines: lines,
    totalPaisa: totalPaisa,
    erpOrderNumber: erpOrderNumber,
    createdAt: _at,
    updatedAt: _at,
  );
}

FakeErpApi _api() {
  return FakeErpApi(
    settings: () => const DebugSettings(),
    random: Random(42),
    delay: _noDelay,
  );
}

void main() {
  group('orderToSapDto', () {
    test('builds the header and line items the ERP reads', () {
      final dto = orderToSapDto(
        _order(
          lines: const <OrderLine>[_emulsionLine, _puttyLine],
          totalPaisa: 714000,
        ),
      );

      expect(dto, <String, Object?>{
        'KUNNR': '0000100024',
        'ZZCLIENT_ID': 'client-1',
        'to_Items': <Map<String, Object?>>[
          <String, Object?>{
            'MATNR': 'DC-EXT-004',
            'KWMENG': '3',
            'NETPR': '1580.00',
          },
          <String, Object?>{
            'MATNR': 'DC-PUT-005',
            'KWMENG': '10',
            'NETPR': '240.00',
          },
        ],
      });
    });

    test('is accepted by FakeErpApi and yields a parseable VBELN', () async {
      final api = _api();
      final order = _order();

      final response = await api.submitOrder(
        orderToSapDto(order),
        idempotencyKey: order.clientOrderId,
      );

      expect(parseOrderResponse(response), '0080000001');
      expect(api.orderCount, 1);

      final dealer = unwrapList(
        await api.fetchDealers(),
      ).firstWhere((record) => record['KUNNR'] == '0000100024');
      expect(dealer['SKFOR'], '214740.00');
    });

    test('resubmitting the same DTO keeps the same VBELN', () async {
      final api = _api();
      final order = _order();

      final first = await api.submitOrder(
        orderToSapDto(order),
        idempotencyKey: order.clientOrderId,
      );
      final second = await api.submitOrder(
        orderToSapDto(order),
        idempotencyKey: order.clientOrderId,
      );

      expect(parseOrderResponse(second), parseOrderResponse(first));
      expect(api.orderCount, 1);
    });
  });

  group('parseOrderResponse', () {
    test('reads a numeric VBELN as text', () {
      expect(
        parseOrderResponse(
          wrapEntity(<String, Object?>{'VBELN': 80000001}),
        ),
        '80000001',
      );
    });

    test('throws when VBELN is missing or blank', () {
      final invalid = <Map<String, Object?>>[
        wrapEntity(<String, Object?>{}),
        wrapEntity(<String, Object?>{'VBELN': null}),
        wrapEntity(<String, Object?>{'VBELN': '   '}),
        <String, Object?>{'d': null},
        <String, Object?>{'nope': 1},
      ];

      for (final json in invalid) {
        expect(
          () => parseOrderResponse(json),
          throwsFormatException,
          reason: 'should reject $json',
        );
      }
    });
  });

  group('orderFromRows', () {
    test('maps a synced order row and its lines', () {
      final row = db.Order(
        id: 'client-1',
        dealerId: '0000100024',
        status: 'synced',
        totalPaisa: 474000,
        erpOrderNumber: '0080000001',
        createdAt: _at,
        updatedAt: _later,
      );
      final lines = <db.OrderLine>[
        const db.OrderLine(
          id: 7,
          orderId: 'client-1',
          sku: 'DC-EXT-004',
          productName: 'MonsoonShield Exterior Emulsion 4L',
          quantity: 3,
          unitPricePaisa: 158000,
          lineTotalPaisa: 474000,
        ),
      ];

      final order = orderFromRows(row, lines);

      expect(order.clientOrderId, 'client-1');
      expect(order.dealerId, '0000100024');
      expect(order.status, OrderStatus.synced);
      expect(order.totalPaisa, 474000);
      expect(order.erpOrderNumber, '0080000001');
      expect(order.rejectionReason, isNull);
      expect(order.replacesOrderId, isNull);
      expect(order.createdAt, _at);
      expect(order.updatedAt, _later);
      expect(order.lines, hasLength(1));
      expect(order.lines.single.sku, 'DC-EXT-004');
      expect(
        order.lines.single.productName,
        'MonsoonShield Exterior Emulsion 4L',
      );
      expect(order.lines.single.quantity, 3);
      expect(order.lines.single.unitPricePaisa, 158000);
      expect(order.lines.single.lineTotalPaisa, 474000);
    });

    test('keeps rejection and resubmission details', () {
      final order = orderFromRows(
        db.Order(
          id: 'client-2',
          dealerId: '0000100023',
          status: 'rejected',
          totalPaisa: 474000,
          rejectionReason: 'CREDIT_LIMIT: order exceeds the credit limit',
          replacesOrderId: 'client-1',
          createdAt: _at,
          updatedAt: _later,
        ),
        const <db.OrderLine>[],
      );

      expect(order.status, OrderStatus.rejected);
      expect(order.rejectionReason, 'CREDIT_LIMIT: order exceeds the credit limit');
      expect(order.replacesOrderId, 'client-1');
      expect(order.erpOrderNumber, isNull);
      expect(order.lines, isEmpty);
    });

    test('falls back to pending for an unknown stored status', () {
      final order = orderFromRows(
        db.Order(
          id: 'client-3',
          dealerId: '0000100024',
          status: 'archived',
          totalPaisa: 0,
          createdAt: _at,
          updatedAt: _at,
        ),
        const <db.OrderLine>[],
      );

      expect(order.status, OrderStatus.pending);
    });
  });

  group('OrderStatus', () {
    test('byName maps stored names and falls back to pending', () {
      for (final status in OrderStatus.values) {
        expect(OrderStatus.byName(status.name), status);
      }

      expect(OrderStatus.byName(null), OrderStatus.pending);
      expect(OrderStatus.byName(''), OrderStatus.pending);
      expect(OrderStatus.byName('SYNCED'), OrderStatus.pending);
      expect(OrderStatus.byName('nonsense'), OrderStatus.pending);
    });
  });

  group('Order.copyWith', () {
    test('replaces fields without touching the original', () {
      final original = _order();
      final updated = original.copyWith(
        status: OrderStatus.synced,
        erpOrderNumber: '0080000001',
        updatedAt: _later,
      );

      expect(updated.clientOrderId, original.clientOrderId);
      expect(updated.lines, original.lines);
      expect(updated.totalPaisa, original.totalPaisa);
      expect(updated.status, OrderStatus.synced);
      expect(updated.erpOrderNumber, '0080000001');
      expect(updated.updatedAt, _later);
      expect(original.status, OrderStatus.pending);
      expect(original.erpOrderNumber, isNull);
    });
  });
}
