import '../../../core/db/app_database.dart' as db;
import '../domain/visit.dart';

/// Builds the OData visit payload that `ErpApi.submitVisit` posts.
///
/// Mirrors a Gateway `VisitSet` create: the dealer, the client-side key used
/// for idempotency, and the GPS evidence SAP keeps for audit.
Map<String, Object?> visitToSapDto(Visit visit) {
  return <String, Object?>{
    'KUNNR': visit.dealerId,
    'ZZCLIENT_ID': visit.id,
    'ZZLAT': visit.lat,
    'ZZLNG': visit.lng,
    'ZZACC': visit.accuracyM,
    'ZZDIST': visit.distanceM,
    'ZZTIME': visit.checkedInAt.toIso8601String(),
  };
}

/// Rebuilds a [Visit] from its `visits` row.
Visit visitFromRow(db.Visit row) {
  return Visit(
    id: row.id,
    dealerId: row.dealerId,
    lat: row.lat,
    lng: row.lng,
    accuracyM: row.accuracyM,
    distanceM: row.distanceM,
    checkedInAt: row.checkedInAt,
    status: VisitStatus.byName(row.status),
  );
}
