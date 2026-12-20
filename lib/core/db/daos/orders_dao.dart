import 'package:drift/drift.dart';

import '../app_database.dart';
import '../enums.dart';
import '../tables.dart';

part 'orders_dao.g.dart';

/// An order row joined with what the list shows next to it: the dealer name
/// and the outbox entry that tracks the push.
class OrderSyncRow {
  /// Creates the joined row; [dealerName] and [outbox] are null when the
  /// dealer or the queue entry is missing.
  const OrderSyncRow({required this.order, this.dealerName, this.outbox});

  /// The order row itself.
  final Order order;

  /// Dealer name resolved from the local `dealers` table.
  final String? dealerName;

  /// The order's outbox entry, which carries attempts and the retry time.
  final OutboxEntry? outbox;
}

/// Stream queries over orders and their lines for the order screens.
@DriftAccessor(tables: [Orders, OrderLines, Dealers, OutboxEntries])
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(super.db);

  /// Joins every order with its dealer name and outbox entry, newest first.
  ///
  /// An order has at most one outbox entry: a resubmission is a new order, so
  /// a left join cannot duplicate rows.
  Stream<List<OrderSyncRow>> watchAllWithSync() {
    final query = select(orders).join(_syncJoins)
      ..orderBy([OrderingTerm.desc(orders.createdAt)]);
    return query.watch().map(
      (rows) => [for (final row in rows) _toSyncRow(row)],
    );
  }

  /// Joins one order with its dealer name and outbox entry.
  Stream<OrderSyncRow?> watchByIdWithSync(String id) {
    final query = select(orders).join(_syncJoins)..where(orders.id.equals(id));
    return query.watchSingleOrNull().map(
      (row) => row == null ? null : _toSyncRow(row),
    );
  }

  /// The newest order that was submitted to replace [orderId], if any.
  Stream<Order?> watchReplacementFor(String orderId) {
    return (select(orders)
          ..where((t) => t.replacesOrderId.equals(orderId))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(1))
        .watchSingleOrNull();
  }

  List<Join> get _syncJoins => [
    leftOuterJoin(dealers, dealers.id.equalsExp(orders.dealerId)),
    leftOuterJoin(
      outboxEntries,
      outboxEntries.entityId.equalsExp(orders.id) &
          outboxEntries.entityType.equalsValue(EntityType.order),
    ),
  ];

  OrderSyncRow _toSyncRow(TypedResult row) {
    return OrderSyncRow(
      order: row.readTable(orders),
      dealerName: row.readTableOrNull(dealers)?.name,
      outbox: row.readTableOrNull(outboxEntries),
    );
  }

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
