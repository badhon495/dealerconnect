import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/erp_api.dart';
import 'package:dealerconnect/core/erp/odata.dart';
import 'package:dealerconnect/core/erp/seed/seed_dealers.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/dealers/data/dealer_repository_impl.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedClock implements Clock {
  _FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}

class _StubErpApi implements ErpApi {
  _StubErpApi(this.dealers);

  final List<Map<String, Object?>> dealers;
  Object? error;

  @override
  Future<Map<String, Object?>> fetchDealers() async {
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return wrapList(dealers);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  DealerRepositoryImpl repository(_StubErpApi erp) {
    return DealerRepositoryImpl(
      dao: db.dealersDao,
      erpApi: erp,
      clock: _FixedClock(DateTime.utc(2026, 12, 20, 9)),
    );
  }

  test('pullFromErp stores seed dealers and skips malformed records', () async {
    final erp = _StubErpApi([
      seedDealers.first,
      <String, Object?>{'KUNNR': '0000999999', 'NAME1': '  '},
      seedDealers[1],
    ]);

    await repository(erp).pullFromErp();

    final dealers = await repository(erp).watchDealers().first;
    expect(
      dealers.map((d) => d.dealerId),
      unorderedEquals(['0000100023', '0000100024']),
    );
    final row = await db.dealersDao.watchById('0000100023').first;
    expect(row?.updatedAt, DateTime.utc(2026, 12, 20, 9));
  });

  test(
    'pullFromErp surfaces a network failure without touching the rows',
    () async {
      final erp = _StubErpApi(seedDealers)..error = ApiException.network();

      await expectLater(
        repository(erp).pullFromErp(),
        throwsA(isA<NetworkException>()),
      );
      expect(await db.dealersDao.watchAll().first, isEmpty);
    },
  );

  test('watchDealer returns null for an unknown id', () async {
    final erp = _StubErpApi(seedDealers);
    expect(await repository(erp).watchDealer('missing').first, isNull);
  });
}
