import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/daos/orders_dao.dart';
import '../../../core/utils/clock.dart';
import '../../orders/domain/order.dart';
import '../domain/reports_repository.dart';
import '../domain/weekly_report.dart';

/// [ReportsRepository] that aggregates orders already stored on the device.
///
/// It reuses the order list's joined stream (order + dealer name) and folds it
/// in Dart: a field rep's local database is small, and one stream keeps the
/// chart, the dealer ranking and the counts in lockstep.
class ReportsRepositoryImpl implements ReportsRepository {
  /// Creates the repository; [clock] decides which week is "this week".
  ReportsRepositoryImpl({required this.ordersDao, required this.clock});

  /// Local orders table the report reads from.
  final OrdersDao ordersDao;

  /// Injectable clock so tests can pin the report to a known week.
  final Clock clock;

  @override
  Stream<WeeklyReport> watchWeeklyReport() {
    return ordersDao.watchAllWithSync().map((rows) => _build(rows));
  }

  WeeklyReport _build(List<OrderSyncRow> rows) {
    final localNow = clock.now().toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    // weekday is 1 for Monday, so this lands on Monday whatever day it is.
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    // Built from calendar parts, not a 7-day Duration, so a DST change inside
    // the week cannot shift the boundary.
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 7,
    );

    final dailyTotals = List<int>.filled(7, 0);
    final dealerTotals = <String, TopDealer>{};
    var pending = 0;
    var synced = 0;
    var rejected = 0;

    for (final row in rows) {
      final order = row.order;
      final createdAt = order.createdAt.toLocal();
      final inWeek =
          !createdAt.isBefore(weekStart) && createdAt.isBefore(weekEnd);
      if (!inWeek) {
        continue;
      }
      switch (OrderStatus.byName(order.status)) {
        case OrderStatus.pending || OrderStatus.syncing || OrderStatus.retrying:
          pending++;
        case OrderStatus.synced:
          synced++;
        case OrderStatus.rejected:
          rejected++;
      }
      // Rejected orders never became business, so they are left out of value.
      if (order.status == OrderStatus.rejected.name) {
        continue;
      }
      // Inside the week the weekday is exactly the Monday-first index.
      dailyTotals[createdAt.weekday - 1] += order.totalPaisa;
      final dealerId = order.dealerId;
      final previous = dealerTotals[dealerId];
      dealerTotals[dealerId] = TopDealer(
        dealerId: dealerId,
        name: row.dealerName ?? dealerId,
        totalPaisa: (previous?.totalPaisa ?? 0) + order.totalPaisa,
      );
    }

    final ranked = dealerTotals.values.toList()
      ..sort((a, b) {
        final byValue = b.totalPaisa.compareTo(a.totalPaisa);
        // Name breaks ties so equal-value dealers keep a stable order.
        return byValue != 0 ? byValue : a.name.compareTo(b.name);
      });

    return WeeklyReport(
      weekStart: weekStart,
      days: [
        for (var index = 0; index < 7; index++)
          DailyOrderValue(
            day: DateTime(
              weekStart.year,
              weekStart.month,
              weekStart.day + index,
            ),
            totalPaisa: dailyTotals[index],
          ),
      ],
      topDealers: ranked.take(5).toList(),
      counts: OrderStatusCounts(
        pending: pending,
        synced: synced,
        rejected: rejected,
      ),
    );
  }
}

/// The app's [ReportsRepository]; tests override the database and clock.
final reportsRepositoryProvider = Provider<ReportsRepository>((ref) {
  final database = ref.watch(appDatabaseProvider);
  return ReportsRepositoryImpl(
    ordersDao: database.ordersDao,
    clock: ref.watch(clockProvider),
  );
});
