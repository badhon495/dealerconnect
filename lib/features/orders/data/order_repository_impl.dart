import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/orders_dao.dart';
import '../../../core/db/daos/outbox_dao.dart';
import '../../../core/db/enums.dart';
import '../../../core/utils/clock.dart';
import '../domain/order.dart';
import '../domain/order_repository.dart';
import '../domain/order_summary.dart';
import 'order_mapper.dart';

/// [OrderRepository] backed by the local `orders`, `order_lines` and
/// `outbox_entries` tables.
class OrderRepositoryImpl implements OrderRepository {
  /// Creates the repository; the clock and id generator are injectable so tests
  /// can pin timestamps and force collisions.
  OrderRepositoryImpl({
    required this.dao,
    required this.outboxDao,
    required this.clock,
    String Function()? generateId,
  }) : _generateId = generateId ?? _uuidV4;

  /// Local orders/lines tables the screens read from.
  final OrdersDao dao;

  /// The queue that carries the order to the ERP.
  final OutboxDao outboxDao;

  /// Stamps the order's timestamps; injectable so tests are deterministic.
  final Clock clock;

  /// Generates the clientOrderId and the outbox id; injectable for tests.
  final String Function() _generateId;

  @override
  Stream<List<Order>> watchOrdersForDealer(String dealerId) {
    return _watchOrders(dao.watchByDealer(dealerId));
  }

  @override
  Stream<List<Order>> watchAllOrders() {
    return _watchOrders(dao.watchAll());
  }

  @override
  Stream<Order?> watchOrder(String id) {
    return dao.watchById(id).asyncMap((row) async {
      if (row == null) {
        return null;
      }
      return orderFromRows(row, await dao.linesFor(row.id));
    });
  }

  @override
  Stream<List<OrderSummary>> watchOrderSummaries() {
    return dao.watchAllWithSync().asyncMap((rows) async {
      final summaries = <OrderSummary>[];
      for (final row in rows) {
        summaries.add(await _summaryFromRow(row));
      }
      return summaries;
    });
  }

  @override
  Stream<OrderSummary?> watchOrderSummary(String id) {
    return dao
        .watchByIdWithSync(id)
        .asyncMap((row) async => row == null ? null : _summaryFromRow(row));
  }

  @override
  Stream<Order?> watchReplacementFor(String orderId) {
    return dao.watchReplacementFor(orderId).asyncMap((row) async {
      if (row == null) {
        return null;
      }
      return orderFromRows(row, await dao.linesFor(row.id));
    });
  }

  /// Adds the lines, which the join does not fetch, to a joined order row.
  Future<OrderSummary> _summaryFromRow(OrderSyncRow row) async {
    final lines = await dao.linesFor(row.order.id);
    return OrderSummary(
      order: orderFromRows(row.order, lines),
      dealerName: row.dealerName ?? row.order.dealerId,
      attempts: row.outbox?.attempts ?? 0,
      nextAttemptAt: row.outbox?.nextAttemptAt,
    );
  }

  @override
  Future<Order> placeOrder({
    required String dealerId,
    required List<OrderLine> lines,
    String? replacesOrderId,
  }) async {
    if (lines.isEmpty) {
      throw ArgumentError.value(
        lines,
        'lines',
        'An order needs at least one line',
      );
    }
    for (final line in lines) {
      if (line.quantity <= 0) {
        throw ArgumentError.value(
          line.quantity,
          'lines',
          'Quantity for ${line.sku} must be positive',
        );
      }
    }

    final now = clock.now();
    final order = Order(
      // Generated once, here: the same value is the ERP idempotency key.
      clientOrderId: _generateId(),
      dealerId: dealerId,
      status: OrderStatus.pending,
      lines: List<OrderLine>.unmodifiable(lines),
      totalPaisa: lines.fold(0, (total, line) => total + line.lineTotalPaisa),
      replacesOrderId: replacesOrderId,
      createdAt: now,
      updatedAt: now,
    );

    // Order, lines and outbox entry must land together or not at all.
    await dao.attachedDatabase.transaction(() async {
      await dao.insertOrder(
        db.OrdersCompanion.insert(
          id: order.clientOrderId,
          dealerId: order.dealerId,
          status: order.status.name,
          totalPaisa: order.totalPaisa,
          replacesOrderId: Value(order.replacesOrderId),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await dao.insertLines([
        for (final line in order.lines)
          db.OrderLinesCompanion.insert(
            orderId: order.clientOrderId,
            sku: line.sku,
            productName: line.productName,
            quantity: line.quantity,
            unitPricePaisa: line.unitPricePaisa,
            lineTotalPaisa: line.lineTotalPaisa,
          ),
      ]);
      await outboxDao.insertEntry(
        db.OutboxEntriesCompanion.insert(
          id: _generateId(),
          entityType: EntityType.order,
          entityId: order.clientOrderId,
          payloadJson: jsonEncode(orderToSapDto(order)),
          status: OutboxStatus.pending,
          attempts: const Value(0),
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    return order;
  }

  /// Rebuilds each order of [rows] with its lines.
  ///
  /// Lines are fetched per order so one stream keeps the whole list current.
  Stream<List<Order>> _watchOrders(Stream<List<db.Order>> rows) {
    return rows.asyncMap((list) async {
      final orders = <Order>[];
      for (final row in list) {
        final lines = await dao.linesFor(row.id);
        orders.add(orderFromRows(row, lines));
      }
      return orders;
    });
  }
}

/// Default id source: uuid v4, the same format the ERP expects as a key.
String _uuidV4() => const Uuid().v4();

/// The app's [OrderRepository]; tests override the database and the clock.
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final database = ref.watch(db.appDatabaseProvider);
  return OrderRepositoryImpl(
    dao: database.ordersDao,
    outboxDao: database.outboxDao,
    clock: ref.watch(clockProvider),
  );
});
