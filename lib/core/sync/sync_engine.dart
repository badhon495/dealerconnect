import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/orders/data/order_mapper.dart';
import '../db/app_database.dart';
import '../db/enums.dart';
import '../erp/api_exception.dart';
import '../erp/erp_api.dart';
import '../erp/fake_erp_api.dart';
import '../utils/clock.dart';
import 'backoff.dart';
import 'refresh_all.dart';

/// Result of one [SyncEngine.syncNow] run.
class SyncReport {
  /// Creates a report; all counts default to zero and no error is recorded.
  const SyncReport({
    this.pushed = 0,
    this.failed = 0,
    this.rejected = 0,
    this.pulled = false,
    this.error,
  });

  /// Outbox entries accepted by the ERP during this run.
  final int pushed;

  /// Entries that failed with a retryable error and will be tried again.
  final int failed;

  /// Entries rejected for a business reason and never retried automatically.
  final int rejected;

  /// Whether the dealer/product pull completed during this run.
  final bool pulled;

  /// First expected failure encountered (push or pull), or `null`.
  final Object? error;
}

/// Drains the outbox to the ERP and then pulls fresh master data.
///
/// Single-flight: concurrent [syncNow] calls share one run and return the same
/// future. Pushing is oldest-first; any entry stuck in `syncing` is recovered
/// by [recoverOnStartup].
class SyncEngine {
  /// Creates the engine; [clock] drives backoff/timestamps and [pull] pulls
  /// master data after a successful push phase.
  SyncEngine({
    required this.db,
    required this.erpApi,
    required this.clock,
    Random? random,
    required this.pull,
  }) : _random = random ?? Random();

  /// Local database holding the outbox and domain rows.
  final AppDatabase db;

  /// ERP boundary used to submit outbox payloads and pull master data.
  final ErpApi erpApi;

  /// Injectable clock so retry timestamps are deterministic in tests.
  final Clock clock;

  /// Injectable randomness for retry jitter.
  final Random _random;

  /// Pulls dealer/product master data into the local database.
  final Future<void> Function() pull;

  Future<SyncReport>? _inFlight;

  bool _syncing = false;

  final StreamController<bool> _syncingController =
      StreamController<bool>.broadcast();

  /// Whether a sync run is in progress right now.
  bool get isSyncingNow => _syncing;

  /// Emits the current run state first, then every change.
  ///
  /// Replaying the current value means a listener that subscribes mid-run
  /// still shows the spinner, not just listeners that were there at the start.
  /// [Stream.multi] keeps the read and the subscription in one synchronous
  /// step, so a run finishing right then cannot slip a `false` in between.
  Stream<bool> get isSyncing => Stream<bool>.multi((controller) {
    controller.add(_syncing);
    final subscription = _syncingController.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = subscription.cancel;
  });

  /// Pushes all due outbox entries, then pulls master data when allowed.
  ///
  /// Single-flight: if a run is in progress, later calls return the same
  /// future instead of starting another run. Expected API failures are
  /// classified and reported, never thrown.
  Future<SyncReport> syncNow() {
    final existing = _inFlight;
    if (existing != null) {
      return existing;
    }
    final completer = Completer<SyncReport>();
    final future = completer.future;
    _inFlight = future;
    _syncing = true;
    _syncingController.add(true);
    unawaited(_runAndComplete(completer));
    return future;
  }

  /// Resets entries left in `syncing` by a crash so they are due again.
  Future<void> recoverOnStartup() async {
    final at = clock.now();
    await db.transaction(() async {
      await db.outboxDao.resetStuckSyncing();
      await (db.update(
        db.orders,
      )..where((t) => t.status.equals('syncing'))).write(
        OrdersCompanion(status: const Value('pending'), updatedAt: Value(at)),
      );
      await (db.update(db.visits)..where((t) => t.status.equals('syncing')))
          .write(const VisitsCompanion(status: Value('pending')));
      await (db.update(db.payments)..where((t) => t.status.equals('syncing')))
          .write(const PaymentsCompanion(status: Value('pending')));
    });
  }

  Future<void> _runAndComplete(Completer<SyncReport> completer) async {
    try {
      completer.complete(await _run());
    } catch (error, stackTrace) {
      completer.completeError(error, stackTrace);
    } finally {
      _inFlight = null;
      _syncing = false;
      _syncingController.add(false);
    }
  }

  Future<SyncReport> _run() async {
    final due = await db.outboxDao.dueEntries(clock.now());
    var pushed = 0;
    var failed = 0;
    var rejected = 0;
    Object? firstError;
    var hitNetwork = false;

    for (final entry in due) {
      final Map<String, Object?> payload;
      try {
        payload = _decodePayload(entry.payloadJson);
      } on FormatException catch (error) {
        // A corrupt payload fails the same way every time: retrying would
        // loop forever, so park it for a human like a business rejection.
        await _markRejected(
          entry,
          'Corrupt outbox payload: $error',
          clock.now(),
        );
        rejected++;
        continue;
      }
      await _markSyncing(entry, clock.now());
      String? vbeln;
      try {
        final response = switch (entry.entityType) {
          EntityType.order => await erpApi.submitOrder(
            payload,
            idempotencyKey: entry.entityId,
          ),
          EntityType.visit => await erpApi.submitVisit(
            payload,
            idempotencyKey: entry.entityId,
          ),
          EntityType.payment => await erpApi.submitPayment(
            payload,
            idempotencyKey: entry.entityId,
          ),
        };
        if (entry.entityType == EntityType.order) {
          vbeln = parseOrderResponse(response);
        }
      } on BusinessException catch (error) {
        await _markRejected(entry, error.message, clock.now());
        rejected++;
        continue;
      } on UnauthorizedException catch (error) {
        // Auth is broken for the whole session; retry this entry but stop.
        await _markRetryableFailure(entry, error.message, clock.now());
        failed++;
        firstError ??= error;
        break;
      } on NetworkException catch (error) {
        // The network is down: retry this entry and leave the rest untouched.
        await _markRetryableFailure(entry, error.message, clock.now());
        failed++;
        firstError ??= error;
        hitNetwork = true;
        break;
      } on ApiException catch (error) {
        // Timeouts and 5xx may have committed; retrying is safe because the
        // clientOrderId is sent as the same idempotency key.
        await _markRetryableFailure(entry, _messageOf(error), clock.now());
        failed++;
        firstError ??= error;
        continue;
      } catch (error) {
        // A malformed/unexpected reply after a request is ambiguous (the ERP
        // may have committed), so retry with the same idempotency key.
        await _markRetryableFailure(entry, error.toString(), clock.now());
        failed++;
        firstError ??= error;
        continue;
      }
      await _markSynced(entry, vbeln: vbeln, at: clock.now());
      pushed++;
    }

    var pulled = false;
    if (!hitNetwork) {
      try {
        await pull();
        await db.syncMetaDao.setLastSyncedAt(clock.now());
        pulled = true;
      } catch (error) {
        // Pull failures (offline, 5xx, malformed envelope) are reported, not
        // thrown: the outbox result above must still reach the caller.
        firstError ??= error;
      }
    }

    return SyncReport(
      pushed: pushed,
      failed: failed,
      rejected: rejected,
      pulled: pulled,
      error: firstError,
    );
  }

  Future<void> _markSyncing(OutboxEntry entry, DateTime at) {
    return db.transaction(() async {
      await db.outboxDao.updateEntry(
        entry.id,
        OutboxEntriesCompanion(
          status: const Value(OutboxStatus.syncing),
          updatedAt: Value(at),
        ),
      );
      switch (entry.entityType) {
        case EntityType.order:
          await (db.update(
            db.orders,
          )..where((t) => t.id.equals(entry.entityId))).write(
            OrdersCompanion(
              status: const Value('syncing'),
              updatedAt: Value(at),
            ),
          );
        case EntityType.visit:
          await (db.update(db.visits)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const VisitsCompanion(status: Value('syncing')));
        case EntityType.payment:
          await (db.update(db.payments)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const PaymentsCompanion(status: Value('syncing')));
      }
    });
  }

  Future<void> _markSynced(
    OutboxEntry entry, {
    required String? vbeln,
    required DateTime at,
  }) {
    return db.transaction(() async {
      await db.outboxDao.updateEntry(
        entry.id,
        OutboxEntriesCompanion(
          status: const Value(OutboxStatus.synced),
          lastError: const Value<String?>(null),
          nextAttemptAt: const Value<DateTime?>(null),
          updatedAt: Value(at),
        ),
      );
      switch (entry.entityType) {
        case EntityType.order:
          await (db.update(
            db.orders,
          )..where((t) => t.id.equals(entry.entityId))).write(
            OrdersCompanion(
              status: const Value('synced'),
              erpOrderNumber: Value(vbeln),
              updatedAt: Value(at),
            ),
          );
        case EntityType.visit:
          await (db.update(db.visits)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const VisitsCompanion(status: Value('synced')));
        case EntityType.payment:
          await (db.update(db.payments)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const PaymentsCompanion(status: Value('synced')));
      }
    });
  }

  Future<void> _markRetryableFailure(
    OutboxEntry entry,
    String message,
    DateTime at,
  ) {
    final attempts = entry.attempts + 1;
    final nextAttemptAt = at.add(backoffDelay(attempts, random: _random));
    return db.transaction(() async {
      await db.outboxDao.updateEntry(
        entry.id,
        OutboxEntriesCompanion(
          status: const Value(OutboxStatus.retryableFailure),
          attempts: Value(attempts),
          lastError: Value(message),
          nextAttemptAt: Value(nextAttemptAt),
          updatedAt: Value(at),
        ),
      );
      switch (entry.entityType) {
        case EntityType.order:
          await (db.update(
            db.orders,
          )..where((t) => t.id.equals(entry.entityId))).write(
            OrdersCompanion(
              status: const Value('retrying'),
              updatedAt: Value(at),
            ),
          );
        case EntityType.visit:
          await (db.update(db.visits)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const VisitsCompanion(status: Value('retrying')));
        case EntityType.payment:
          await (db.update(db.payments)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const PaymentsCompanion(status: Value('retrying')));
      }
    });
  }

  Future<void> _markRejected(OutboxEntry entry, String message, DateTime at) {
    return db.transaction(() async {
      await db.outboxDao.updateEntry(
        entry.id,
        OutboxEntriesCompanion(
          status: const Value(OutboxStatus.rejected),
          lastError: Value(message),
          nextAttemptAt: const Value<DateTime?>(null),
          updatedAt: Value(at),
        ),
      );
      switch (entry.entityType) {
        case EntityType.order:
          await (db.update(
            db.orders,
          )..where((t) => t.id.equals(entry.entityId))).write(
            OrdersCompanion(
              status: const Value('rejected'),
              rejectionReason: Value(message),
              updatedAt: Value(at),
            ),
          );
        case EntityType.visit:
          await (db.update(db.visits)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const VisitsCompanion(status: Value('rejected')));
        case EntityType.payment:
          await (db.update(db.payments)
                ..where((t) => t.id.equals(entry.entityId)))
              .write(const PaymentsCompanion(status: Value('rejected')));
      }
    });
  }

  Map<String, Object?> _decodePayload(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Outbox payload is not a JSON object');
    }
    return Map<String, Object?>.from(decoded);
  }

  String _messageOf(ApiException error) {
    return switch (error) {
      NetworkException(:final message) => message,
      ApiTimeoutException(:final message) => message,
      ServerException(:final message) => message,
      BusinessException(:final message) => message,
      UnauthorizedException(:final message) => message,
    };
  }
}

/// The app's sync engine; pulls dealers and products after pushing the outbox.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    db: ref.watch(appDatabaseProvider),
    erpApi: ref.watch(erpApiProvider),
    clock: ref.watch(clockProvider),
    pull: () => ref.read(refreshAllProvider)(),
  );
});

/// Live count of outbox entries still waiting for sync (app-bar badge).
final pendingCountProvider = StreamProvider<int>((ref) {
  return ref.watch(appDatabaseProvider).outboxDao.watchPendingCount();
});

/// Whether a sync run is in progress (app-bar spinner).
final isSyncingProvider = StreamProvider<bool>((ref) {
  return ref.watch(syncEngineProvider).isSyncing;
});

/// Live timestamp of the last successful pull (the "last synced" label).
final lastSyncedAtProvider = StreamProvider<DateTime?>((ref) {
  return ref.watch(appDatabaseProvider).syncMetaDao.watchLastSyncedAt();
});
