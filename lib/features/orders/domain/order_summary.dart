import 'order.dart';

/// An order plus what the list and detail screens show beside the order row:
/// the dealer's name and the latest outbox attempt.
class OrderSummary {
  /// Creates a summary; [attempts] and [nextAttemptAt] come from the outbox.
  const OrderSummary({
    required this.order,
    required this.dealerName,
    this.attempts = 0,
    this.nextAttemptAt,
  });

  /// The order together with its lines.
  final Order order;

  /// Dealer name from the local table, falling back to the dealer id.
  final String dealerName;

  /// Push attempts recorded on the order's outbox entry.
  final int attempts;

  /// When the outbox will retry a `retrying` order, if it is waiting.
  final DateTime? nextAttemptAt;
}
