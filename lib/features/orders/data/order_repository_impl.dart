import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/orders_dao.dart';
import '../domain/order.dart';
import '../domain/order_repository.dart';
import 'order_mapper.dart';

/// [OrderRepository] read side backed by the local `orders`/`order_lines` tables.
class OrderRepositoryImpl implements OrderRepository {
  /// Creates the repository around the orders DAO.
  OrderRepositoryImpl({required this.dao});

  /// Local tables the order screens read from.
  final OrdersDao dao;

  @override
  Stream<List<Order>> watchOrdersForDealer(String dealerId) {
    return dao.watchByDealer(dealerId).asyncMap((rows) async {
      final orders = <Order>[];
      for (final row in rows) {
        // Lines are fetched per order so one dealer's history rebuilds with a
        // single stream, newest order first.
        final lines = await dao.linesFor(row.id);
        orders.add(orderFromRows(row, lines));
      }
      return orders;
    });
  }
}

/// The app's [OrderRepository]; tests override the database provider.
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return OrderRepositoryImpl(dao: ref.watch(db.appDatabaseProvider).ordersDao);
});
