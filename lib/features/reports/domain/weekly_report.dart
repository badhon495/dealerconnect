/// Value of the orders placed on one day of the report week.
class DailyOrderValue {
  /// Creates one day's total; [day] is local midnight.
  const DailyOrderValue({required this.day, required this.totalPaisa});

  /// Local midnight of the day, Monday first.
  final DateTime day;

  /// Sum of the non-rejected orders created that day, in paisa.
  final int totalPaisa;
}

/// A dealer ranked by the value of this week's orders.
class TopDealer {
  /// Creates a ranked dealer entry.
  const TopDealer({
    required this.dealerId,
    required this.name,
    required this.totalPaisa,
  });

  /// SAP customer number (`KUNNR`).
  final String dealerId;

  /// Dealer name from the local table, falling back to [dealerId].
  final String name;

  /// Sum of this week's non-rejected order values, in paisa.
  final int totalPaisa;
}

/// This week's order counts by sync state.
///
/// [pending] groups everything still in flight (`pending`, `syncing` and
/// `retrying`) because the rep only cares "is it done or not".
class OrderStatusCounts {
  /// Creates the counts; every field defaults to zero.
  const OrderStatusCounts({
    this.pending = 0,
    this.synced = 0,
    this.rejected = 0,
  });

  /// Orders waiting for the outbox (pending, syncing or retrying).
  final int pending;

  /// Orders accepted by the ERP.
  final int synced;

  /// Orders refused by the ERP for a business reason.
  final int rejected;
}

/// Everything the reports screen shows for the current week.
class WeeklyReport {
  /// Creates a report; [days] is always Monday..Sunday (seven entries).
  const WeeklyReport({
    required this.weekStart,
    required this.days,
    required this.topDealers,
    required this.counts,
  });

  /// Local midnight of this week's Monday.
  final DateTime weekStart;

  /// Order value per day, Monday first.
  final List<DailyOrderValue> days;

  /// Up to five dealers with the highest order value this week.
  final List<TopDealer> topDealers;

  /// Counts of this week's orders by sync state.
  final OrderStatusCounts counts;

  /// Sum of all seven days, in paisa.
  int get weekTotalPaisa =>
      days.fold(0, (total, day) => total + day.totalPaisa);

  /// Whether any non-rejected order was placed this week.
  bool get hasOrders => days.any((day) => day.totalPaisa > 0);
}
