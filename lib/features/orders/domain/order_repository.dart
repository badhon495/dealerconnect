import 'order.dart';

/// Read side of orders until the offline outbox lands in Phase 3.
///
/// Creating and syncing orders is added by the sync engine; screens only need
/// the local database for now.
abstract class OrderRepository {
  /// Streams [dealerId]'s orders, newest first, each with its lines.
  Stream<List<Order>> watchOrdersForDealer(String dealerId);
}
