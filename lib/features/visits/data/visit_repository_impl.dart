import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart' as db;
import '../../../core/db/daos/outbox_dao.dart';
import '../../../core/db/daos/visits_dao.dart';
import '../../../core/db/enums.dart';
import '../../../core/location/location_providers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/geo.dart';
import '../../dealers/domain/dealer.dart';
import '../domain/check_in_result.dart';
import '../domain/visit.dart';
import '../domain/visit_repository.dart';
import 'visit_mapper.dart';

/// [VisitRepository] backed by the local `visits` and `outbox_entries` tables.
class VisitRepositoryImpl implements VisitRepository {
  /// Creates the repository; location, clock and id generator are injectable
  /// so tests can pin the fix, timestamps and ids.
  VisitRepositoryImpl({
    required this.dao,
    required this.outboxDao,
    required this.locationService,
    required this.clock,
    String Function()? generateId,
  }) : _generateId = generateId ?? _uuidV4;

  /// Local visits table the screens read from.
  final VisitsDao dao;

  /// The queue that carries the visit to the ERP.
  final OutboxDao outboxDao;

  /// Source of the rep's position (device GPS or the debug mock).
  final LocationService locationService;

  /// Stamps the visit timestamp; injectable so tests are deterministic.
  final Clock clock;

  /// Generates the visit id and the outbox id; injectable for tests.
  final String Function() _generateId;

  @override
  Stream<List<Visit>> watchVisitsForDealer(String dealerId) {
    return dao
        .watchByDealer(dealerId)
        .map((rows) => rows.map(visitFromRow).toList(growable: false));
  }

  @override
  Future<CheckInResult> checkIn(Dealer dealer) async {
    final location = await locationService.currentPosition();
    if (location is! LocationFix) {
      return CheckInNoLocation(location);
    }
    final dealerLat = dealer.lat;
    final dealerLng = dealer.lng;
    if (dealerLat == null || dealerLng == null) {
      return const CheckInDealerHasNoCoordinates();
    }

    final distanceM = haversineMeters(
      location.lat,
      location.lng,
      dealerLat,
      dealerLng,
    );
    if (distanceM > checkInRadiusMeters) {
      return CheckInTooFar(distanceM);
    }

    final now = clock.now();
    final visit = Visit(
      // Generated once, here: the same value is the ERP idempotency key.
      id: _generateId(),
      dealerId: dealer.dealerId,
      lat: location.lat,
      lng: location.lng,
      accuracyM: location.accuracyM,
      distanceM: distanceM,
      checkedInAt: now,
      status: VisitStatus.pending,
    );

    // Visit and outbox entry must land together or not at all.
    await dao.attachedDatabase.transaction(() async {
      await dao.insert(
        db.VisitsCompanion.insert(
          id: visit.id,
          dealerId: visit.dealerId,
          lat: Value(visit.lat),
          lng: Value(visit.lng),
          accuracyM: Value(visit.accuracyM),
          distanceM: Value(visit.distanceM),
          checkedInAt: now,
          status: visit.status.name,
        ),
      );
      await outboxDao.insertEntry(
        db.OutboxEntriesCompanion.insert(
          id: _generateId(),
          entityType: EntityType.visit,
          entityId: visit.id,
          payloadJson: jsonEncode(visitToSapDto(visit)),
          status: OutboxStatus.pending,
          attempts: const Value(0),
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    return CheckInAccepted(visit);
  }
}

/// Default id source: uuid v4, the same format the ERP expects as a key.
String _uuidV4() => const Uuid().v4();

/// The app's [VisitRepository]; tests override the database and the location.
final visitRepositoryProvider = Provider<VisitRepository>((ref) {
  final database = ref.watch(db.appDatabaseProvider);
  return VisitRepositoryImpl(
    dao: database.visitsDao,
    outboxDao: database.outboxDao,
    locationService: ref.watch(locationServiceProvider),
    clock: ref.watch(clockProvider),
  );
});
