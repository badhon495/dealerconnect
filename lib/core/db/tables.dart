import 'package:drift/drift.dart';

import 'enums.dart';

/// A dealer row in the `dealers` table.
///
/// `id` is the dealer number used by the ERP (`KUNNR`).
class Dealers extends Table {
  /// Primary key; equals the dealerId.
  TextColumn get id => text()();

  TextColumn get name => text()();
  TextColumn get area => text().nullable()();
  RealColumn get lat => real().nullable()();
  RealColumn get lng => real().nullable()();
  IntColumn get creditLimitPaisa => integer()();
  IntColumn get outstandingPaisa => integer()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A product row in the `products` table.
///
/// `sku` is the primary key (the QR payload equals the SKU).
class Products extends Table {
  /// Primary key; equals the SKU.
  TextColumn get sku => text()();

  TextColumn get name => text()();
  TextColumn get unit => text().nullable()();
  IntColumn get pricePaisa => integer()();
  TextColumn get qrPayload => text().nullable()();

  /// Packs in stock at the last pull; null when not known yet.
  IntColumn get stock => integer().nullable()();

  @override
  Set<Column> get primaryKey => {sku};
}

/// An order row in the `orders` table.
///
/// `id` is the clientOrderId, generated on the device and used as the
/// idempotency key when the order is pushed to the ERP.
class Orders extends Table {
  /// Primary key; equals the clientOrderId (a uuid).
  TextColumn get id => text()();

  TextColumn get dealerId => text()();
  TextColumn get status => text()();
  IntColumn get totalPaisa => integer()();
  TextColumn get erpOrderNumber => text().nullable()();
  TextColumn get rejectionReason => text().nullable()();
  TextColumn get replacesOrderId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A line of an order in the `order_lines` table.
///
/// `id` is an autoincrementing row id.
class OrderLines extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get orderId => text()();
  TextColumn get sku => text()();
  TextColumn get productName => text()();
  IntColumn get quantity => integer()();
  IntColumn get unitPricePaisa => integer()();
  IntColumn get lineTotalPaisa => integer()();
}

/// A check-in visit in the `visits` table.
class Visits extends Table {
  /// Primary key; a uuid.
  TextColumn get id => text()();

  TextColumn get dealerId => text()();
  RealColumn get lat => real().nullable()();
  RealColumn get lng => real().nullable()();
  RealColumn get accuracyM => real().nullable()();
  RealColumn get distanceM => real().nullable()();
  DateTimeColumn get checkedInAt => dateTime()();
  TextColumn get status => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A payment record in the `payments` table.
class Payments extends Table {
  /// Primary key; a uuid.
  TextColumn get id => text()();

  TextColumn get dealerId => text()();
  IntColumn get amountPaisa => integer()();
  TextColumn get method => text()();
  TextColumn get reference => text().nullable()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// An entry in the `outbox_entries` table (the offline sync queue).
///
/// `status` and `entityType` are stored as text holding the enum's name.
class OutboxEntries extends Table {
  /// Primary key; a uuid.
  TextColumn get id => text()();

  TextColumn get entityType => textEnum<EntityType>()();
  TextColumn get entityId => text()();
  TextColumn get payloadJson => text()();
  TextColumn get status => textEnum<OutboxStatus>()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get nextAttemptAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

/// A key/value row in the `sync_meta` table (e.g. `last_synced_at`).
class SyncMeta extends Table {
  /// Primary key; the meta key.
  TextColumn get key => text()();

  TextColumn get value => text().nullable()();

  @override
  Set<Column> get primaryKey => {key};
}
