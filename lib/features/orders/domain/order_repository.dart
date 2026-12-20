import 'order.dart';
import 'order_summary.dart';

/// Read/write boundary for orders.
///
/// Screens read drift-backed streams; [placeOrder] is the only write path and
/// it stores the order and its outbox entry together, so the sync engine can
/// push it later.
abstract class OrderRepository {
  /// Streams [dealerId]'s orders, newest first, each with its lines.
  Stream<List<Order>> watchOrdersForDealer(String dealerId);

  /// Streams every order, newest first, each with its lines.
  Stream<List<Order>> watchAllOrders();

  /// Streams one order with its lines, or `null` when the id is unknown.
  Stream<Order?> watchOrder(String id);

  /// Streams every order with its dealer name and outbox attempt info,
  /// newest first; this is what the order list renders.
  Stream<List<OrderSummary>> watchOrderSummaries();

  /// Streams one order summary, or `null` when the id is unknown.
  Stream<OrderSummary?> watchOrderSummary(String id);

  /// Streams the order submitted to replace [orderId], if one exists.
  Stream<Order?> watchReplacementFor(String orderId);

  /// Saves a new order locally and queues it for the ERP in one transaction.
  ///
  /// The `clientOrderId` is generated here, once, and doubles as the ERP
  /// idempotency key, so retries can never create a duplicate. Throws
  /// [ArgumentError] when [lines] is empty or a quantity is not positive, before
  /// anything is written. [replacesOrderId] links a resubmission to the
  /// rejected order it replaces.
  Future<Order> placeOrder({
    required String dealerId,
    required List<OrderLine> lines,
    String? replacesOrderId,
  });
}
