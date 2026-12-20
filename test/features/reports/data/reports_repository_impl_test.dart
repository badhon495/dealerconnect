import 'package:dealerconnect/core/db/app_database.dart' as database;
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/reports/data/reports_repository_impl.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedClock implements Clock {
  _FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}

void main() {
  late database.AppDatabase db;

  // Wednesday 23 Dec 2026: the report week is Mon 21 .. Sun 27.
  final now = DateTime(2026, 12, 23, 12);

  setUp(() {
    db = database.AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> addDealer(String id, String name) {
    return db
        .into(db.dealers)
        .insert(
          database.DealersCompanion.insert(
            id: id,
            name: name,
            creditLimitPaisa: 100000,
            outstandingPaisa: 0,
            updatedAt: now.toUtc(),
          ),
        );
  }

  Future<void> addOrder({
    required String id,
    required String dealerId,
    required int totalPaisa,
    required String status,
    required DateTime localCreatedAt,
  }) {
    return db
        .into(db.orders)
        .insert(
          database.OrdersCompanion.insert(
            id: id,
            dealerId: dealerId,
            status: status,
            totalPaisa: totalPaisa,
            createdAt: localCreatedAt.toUtc(),
            updatedAt: localCreatedAt.toUtc(),
          ),
        );
  }

  ReportsRepositoryImpl repository() {
    return ReportsRepositoryImpl(
      ordersDao: db.ordersDao,
      clock: _FixedClock(now.toUtc()),
    );
  }

  test(
    'keeps only Monday..Sunday of the current week and excludes rejected',
    () async {
      await addDealer('A', 'Alpha Paints');
      await addDealer('B', 'Beta Colours');
      await addDealer('C', 'Gamma Traders');
      await addOrder(
        id: 'mon-a',
        dealerId: 'A',
        totalPaisa: 1000,
        status: 'synced',
        localCreatedAt: DateTime(2026, 12, 21, 9),
      );
      await addOrder(
        id: 'wed-b',
        dealerId: 'B',
        totalPaisa: 2500,
        status: 'synced',
        localCreatedAt: DateTime(2026, 12, 23, 9),
      );
      await addOrder(
        id: 'sun-a',
        dealerId: 'A',
        totalPaisa: 500,
        status: 'pending',
        localCreatedAt: DateTime(2026, 12, 27, 23),
      );
      // Sunday before the week and Monday after it: both out of range.
      await addOrder(
        id: 'prev-sun-c',
        dealerId: 'C',
        totalPaisa: 9000,
        status: 'synced',
        localCreatedAt: DateTime(2026, 12, 20, 9),
      );
      await addOrder(
        id: 'next-mon-c',
        dealerId: 'C',
        totalPaisa: 4000,
        status: 'synced',
        localCreatedAt: DateTime(2026, 12, 28),
      );
      // In the week, but rejected: counted as rejected, not as value.
      await addOrder(
        id: 'wed-rejected',
        dealerId: 'B',
        totalPaisa: 7000,
        status: 'rejected',
        localCreatedAt: DateTime(2026, 12, 23, 10),
      );

      final report = await repository().watchWeeklyReport().first;

      expect(report.weekStart, DateTime(2026, 12, 21));
      expect(report.days.map((day) => day.totalPaisa), [
        1000,
        0,
        2500,
        0,
        0,
        0,
        500,
      ]);
      expect(report.weekTotalPaisa, 4000);
      expect(report.days.first.day, DateTime(2026, 12, 21));
      expect(report.days.last.day, DateTime(2026, 12, 27));
      expect(report.counts.pending, 1);
      expect(report.counts.synced, 2);
      expect(report.counts.rejected, 1);
      expect(report.topDealers.map((dealer) => dealer.dealerId), ['B', 'A']);
      expect(report.topDealers.first.totalPaisa, 2500);
      expect(report.topDealers.first.name, 'Beta Colours');
    },
  );

  test('ranks dealers by value and keeps only the top five', () async {
    for (var index = 1; index <= 6; index++) {
      await addDealer('D$index', 'Dealer $index');
      await addOrder(
        id: 'order-$index',
        dealerId: 'D$index',
        totalPaisa: index * 100,
        status: 'synced',
        localCreatedAt: DateTime(2026, 12, 22, index),
      );
    }

    final report = await repository().watchWeeklyReport().first;

    expect(report.topDealers.length, 5);
    expect(report.topDealers.map((dealer) => dealer.totalPaisa), [
      600,
      500,
      400,
      300,
      200,
    ]);
    expect(report.topDealers.first.dealerId, 'D6');
    expect(
      report.topDealers.map((dealer) => dealer.dealerId),
      isNot(contains('D1')),
    );
  });

  test('an empty week still has seven zero days and no orders', () async {
    final report = await repository().watchWeeklyReport().first;

    expect(report.hasOrders, isFalse);
    expect(report.days.length, 7);
    expect(report.days.every((day) => day.totalPaisa == 0), isTrue);
    expect(report.topDealers, isEmpty);
    expect(report.counts.pending, 0);
    expect(report.counts.synced, 0);
    expect(report.counts.rejected, 0);
  });
}
