import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/db/app_database.dart';
import '../core/erp/api_exception.dart';
import '../core/sync/sync_engine.dart';
import '../core/utils/date.dart';
import '../core/utils/logger.dart';

/// App-bar sync control: pending badge, last-sync tooltip and tap to sync.
///
/// Shown on the main screens so the rep always sees whether work is waiting,
/// with a spinner while a run is in flight.
class SyncStatusAction extends ConsumerWidget {
  /// Creates the action.
  const SyncStatusAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingCountProvider).value ?? 0;
    final lastSyncedAt = ref.watch(lastSyncedAtProvider).value;
    final syncing = ref.watch(isSyncingProvider).value ?? false;
    // Right padding keeps the badge from being clipped by the screen edge.
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconButton(
        key: const Key('sync-status-action'),
        tooltip: lastSyncedAt == null
            ? 'Never synced'
            : 'Last synced ${formatClockTime(lastSyncedAt)}',
        onPressed: () => syncWithFeedback(context, ref),
        icon: Badge(
          isLabelVisible: pending > 0,
          label: Text('$pending'),
          child: syncing
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_sync_outlined),
        ),
      ),
    );
  }
}

/// Runs one sync and reports the outcome in a SnackBar.
///
/// Shared by the app-bar action and the order list's pull-to-refresh; the
/// engine already classifies expected failures into the report, so only truly
/// unexpected errors are logged here.
Future<void> syncWithFeedback(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final report = await ref.read(syncEngineProvider).syncNow();
    final waiting = await ref
        .read(appDatabaseProvider)
        .outboxDao
        .pendingCount();
    if (!context.mounted) {
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text(syncSummary(report, waiting: waiting))),
    );
  } catch (error, stackTrace) {
    log('Sync failed: $error\n$stackTrace');
    if (!context.mounted) {
      return;
    }
    messenger.showSnackBar(
      const SnackBar(content: Text('Sync failed — try again')),
    );
  }
}

/// One-line summary of a sync run for the SnackBar.
///
/// Examples: `Synced 2 · 1 rejected`, `Offline — 3 waiting`, `All up to date`.
String syncSummary(SyncReport report, {required int waiting}) {
  if (report.error is NetworkException) {
    return 'Offline — $waiting waiting';
  }
  final parts = <String>[
    if (report.pushed > 0) 'Synced ${report.pushed}',
    if (report.rejected > 0) '${report.rejected} rejected',
    if (report.failed > 0) '${report.failed} to retry',
  ];
  if (parts.isEmpty) {
    return report.error == null
        ? 'All up to date'
        : 'Sync finished with a problem';
  }
  return parts.join(' · ');
}
