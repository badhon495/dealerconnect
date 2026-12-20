/// Entity type of an [OutboxEntryData] row (see `outbox_entries.entity_type`).
///
/// The enum is stored in the database as its name (e.g. `order`), so the
/// column values and the Dart values always agree.
enum EntityType { order, visit, payment }

/// Sync status of an [OutboxEntryData] row (see `outbox_entries.status`).
///
/// The enum is stored in the database as its name (e.g. `pending`), which is
/// the "name-based conversion" between the column text and the Dart enum.
enum OutboxStatus {
  pending,
  syncing,
  synced,
  retryableFailure,
  rejected,
}
