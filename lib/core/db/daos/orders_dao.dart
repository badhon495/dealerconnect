import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'orders_dao.g.dart';

/// Stream queries over orders and their lines for the order screens.
@DriftAccessor(tables: [Orders, OrderLines])
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(super.db);

  /// Streams every order, newest first.
  Stream<List<Order>> watchAll() {
    return (select(
      orders,
    )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();
  }

  /// Streams one dealer's orders, newest first.
  Stream<List<Order>> watchByDealer(String dealerId) {
    return (select(orders)
          ..where((t) => t.dealerId.equals(dealerId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Streams a single order, or `null` when the id is unknown.
  Stream<Order?> watchById(String id) {
    return (select(orders)..where((t) => t.id.equals(id))).watchSingleOrNull();
  }

  /// Reads the lines of [orderId] in insertion order.
  ///
  /// Used when rebuilding a list of orders, where one snapshot per order is
  /// enough and a stream per order would be wasteful.
  Future<List<OrderLine>> linesFor(String orderId) {
    return (select(orderLines)
          ..where((t) => t.orderId.equals(orderId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  /// Streams the lines of [orderId] in insertion order.
  Stream<List<OrderLine>> watchLines(String orderId) {
    return (select(orderLines)
          ..where((t) => t.orderId.equals(orderId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  /// Inserts a new order row; used inside the place-order transaction.
  Future<void> insertOrder(OrdersCompanion order) async {
    await into(orders).insert(order);
  }

  /// Inserts all lines of a new order in one batch.
  Future<void> insertLines(List<OrderLinesCompanion> lines) async {
    if (lines.isEmpty) return;
    await batch((b) => b.insertAll(orderLines, lines));
  }
}
