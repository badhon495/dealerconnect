import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'sync_meta_dao.g.dart';

/// Key/value metadata for the sync engine (e.g. last successful pull).
@DriftAccessor(tables: [SyncMeta])
class SyncMetaDao extends DatabaseAccessor<AppDatabase>
    with _$SyncMetaDaoMixin {
  SyncMetaDao(super.db);

  /// Row key holding the last successful pull timestamp.
  static const String lastSyncedAtKey = 'last_synced_at';

  /// Reads the last successful pull time, or `null` if none happened yet.
  Future<DateTime?> lastSyncedAt() async {
    final row = await (select(
      syncMeta,
    )..where((t) => t.key.equals(lastSyncedAtKey))).getSingleOrNull();
    return _parse(row?.value);
  }

  /// Persists the last successful pull time.
  Future<void> setLastSyncedAt(DateTime value) async {
    await into(syncMeta).insertOnConflictUpdate(
      SyncMetaCompanion.insert(
        key: lastSyncedAtKey,
        value: Value(value.toIso8601String()),
      ),
    );
  }

  /// Streams the last successful pull time so the UI can show it live.
  Stream<DateTime?> watchLastSyncedAt() {
    return (select(syncMeta)..where((t) => t.key.equals(lastSyncedAtKey)))
        .watchSingleOrNull()
        .map((row) => _parse(row?.value));
  }

  DateTime? _parse(String? raw) => raw == null ? null : DateTime.tryParse(raw);
}
