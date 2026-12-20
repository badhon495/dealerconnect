import 'dart:convert';

import 'package:dealerconnect/core/db/app_database.dart' as database;
import 'package:dealerconnect/core/db/enums.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:dealerconnect/core/location/location_service.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/core/utils/clock.dart';
import 'package:dealerconnect/features/dealers/domain/dealer.dart';
import 'package:dealerconnect/features/visits/data/visit_repository_impl.dart';
import 'package:dealerconnect/features/visits/domain/check_in_result.dart';
import 'package:dealerconnect/features/visits/domain/visit.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedClock implements Clock {
  _FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}

/// Returns a scripted [LocationResult] and records settings opens.
class _FakeLocationService implements LocationService {
  _FakeLocationService(this.result);

  LocationResult result;
  int openSettingsCalls = 0;

  @override
  Future<LocationResult> currentPosition() async => result;

  @override
  Future<bool> openSettings() async {
    openSettingsCalls++;
    return true;
  }
}

/// Generates `id-0`, `id-1`, ... so each write is predictable in assertions.
class _SequenceIds {
  int _next = 0;

  String call() => 'id-${_next++}';
}

Future<void> _noDelay(Duration _) async {}

const _dealer = Dealer(
  dealerId: '0000100024',
  name: 'Rahman Paint House',
  area: 'Dhanmondi',
  lat: 23.75,
  lng: 90.39,
  creditLimitPaisa: 1000000,
  outstandingPaisa: 100000,
);

/// A fix due north of the dealer; one degree of latitude is ~111,195 m with
/// the Earth radius haversineMeters uses.
LocationFix _fixNorthOfDealer(double meters) {
  return LocationFix(
    lat: _dealer.lat! + meters / 111195,
    lng: _dealer.lng!,
    accuracyM: 5,
    isMock: true,
  );
}

void main() {
  late database.AppDatabase db;

  final now = DateTime.utc(2026, 12, 20, 9);

  setUp(() {
    db = database.AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  VisitRepositoryImpl repository({
    LocationService? location,
    String Function()? generateId,
  }) {
    return VisitRepositoryImpl(
      dao: db.visitsDao,
      outboxDao: db.outboxDao,
      locationService: location ?? _FakeLocationService(_fixNorthOfDealer(0)),
      clock: _FixedClock(now),
      generateId: generateId ?? _SequenceIds().call,
    );
  }

  test(
    'checkIn within the radius stores the visit and its outbox entry',
    () async {
      final fix = _fixNorthOfDealer(199);
      final repo = repository(location: _FakeLocationService(fix));

      final result = await repo.checkIn(_dealer);

      expect(result, isA<CheckInAccepted>());
      final visit = (result as CheckInAccepted).visit;
      expect(visit.id, 'id-0');
      expect(visit.dealerId, _dealer.dealerId);
      expect(visit.status, VisitStatus.pending);
      expect(visit.lat, fix.lat);
      expect(visit.lng, fix.lng);
      expect(visit.distanceM, closeTo(199, 1));
      expect(visit.accuracyM, 5);
      expect(visit.checkedInAt, now);

      final visitRow = await db.select(db.visits).getSingle();
      expect(visitRow.id, visit.id);
      expect(visitRow.dealerId, _dealer.dealerId);
      expect(visitRow.status, 'pending');
      expect(visitRow.checkedInAt, now);
      expect(visitRow.distanceM, closeTo(199, 1));

      final outboxRow = await db.select(db.outboxEntries).getSingle();
      expect(outboxRow.id, 'id-1');
      expect(outboxRow.entityType, EntityType.visit);
      expect(outboxRow.entityId, visit.id);
      expect(outboxRow.status, OutboxStatus.pending);
      expect(outboxRow.attempts, 0);

      final payload = Map<String, Object?>.from(
        jsonDecode(outboxRow.payloadJson) as Map,
      );
      expect(payload['KUNNR'], _dealer.dealerId);
      expect(payload['ZZCLIENT_ID'], visit.id);
      expect(payload['ZZLAT'], visit.lat);
      expect(payload['ZZLNG'], visit.lng);
      expect(payload['ZZACC'], 5.0);
      expect(payload['ZZDIST'], visit.distanceM);
      expect(payload['ZZTIME'], now.toIso8601String());

      final watched = await repo.watchVisitsForDealer(_dealer.dealerId).first;
      expect(watched.single.id, visit.id);
    },
  );

  test(
    'checkIn just outside the radius is too far and writes nothing',
    () async {
      final repo = repository(
        location: _FakeLocationService(_fixNorthOfDealer(201)),
      );

      final result = await repo.checkIn(_dealer);

      expect(result, isA<CheckInTooFar>());
      expect((result as CheckInTooFar).distanceM, closeTo(201, 1));
      expect(await db.select(db.visits).get(), isEmpty);
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    },
  );

  test('a failing outbox insert rolls the visit back', () async {
    // A fixed id generator makes the outbox insert collide with this row.
    const fixedId = 'fixed-id';
    await db.outboxDao.insertEntry(
      database.OutboxEntriesCompanion.insert(
        id: fixedId,
        entityType: EntityType.visit,
        entityId: 'already-queued',
        payloadJson: '{}',
        status: OutboxStatus.pending,
        createdAt: now,
        updatedAt: now,
      ),
    );

    final repo = repository(
      location: _FakeLocationService(_fixNorthOfDealer(10)),
      generateId: () => fixedId,
    );

    await expectLater(repo.checkIn(_dealer), throwsA(isA<Exception>()));

    expect(await db.select(db.visits).get(), isEmpty);
    final outboxRows = await db.select(db.outboxEntries).get();
    expect(outboxRows, hasLength(1));
    expect(outboxRows.single.entityId, 'already-queued');
  });

  test('a denied permission maps to CheckInNoLocation', () async {
    final repo = repository(
      location: _FakeLocationService(const LocationPermissionDenied()),
    );

    final result = await repo.checkIn(_dealer);

    expect(result, isA<CheckInNoLocation>());
    expect(
      (result as CheckInNoLocation).location,
      isA<LocationPermissionDenied>(),
    );
    expect(await db.select(db.visits).get(), isEmpty);
    expect(await db.select(db.outboxEntries).get(), isEmpty);
  });

  test('a dealer without coordinates cannot be checked in', () async {
    const coordinateLess = Dealer(
      dealerId: '0000100025',
      name: 'No Map Paint Store',
      creditLimitPaisa: 0,
      outstandingPaisa: 0,
    );
    final repo = repository();

    final result = await repo.checkIn(coordinateLess);

    expect(result, isA<CheckInDealerHasNoCoordinates>());
    expect(await db.select(db.visits).get(), isEmpty);
  });

  test('SyncEngine pushes a checked-in visit to synced', () async {
    final repo = repository(
      location: _FakeLocationService(_fixNorthOfDealer(10)),
    );
    await repo.checkIn(_dealer);

    const settings = DebugSettings(minLatencyMs: 0, maxLatencyMs: 0);
    final api = FakeErpApi(settings: () => settings, delay: _noDelay);
    final engine = SyncEngine(
      db: db,
      erpApi: api,
      clock: _FixedClock(now),
      pull: () async {},
    );

    final report = await engine.syncNow();

    expect(report.pushed, 1);
    expect(report.failed, 0);
    expect(report.rejected, 0);
    final visitRow = await db.select(db.visits).getSingle();
    expect(visitRow.status, 'synced');
    final outboxRow = await db.select(db.outboxEntries).getSingle();
    expect(outboxRow.status, OutboxStatus.synced);
    expect(outboxRow.lastError, isNull);
  });
}
