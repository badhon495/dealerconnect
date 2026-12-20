import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_drawer.dart';
import '../../features/dealers/data/dealer_repository_impl.dart';
import '../../features/dealers/domain/dealer.dart';
import '../db/app_database.dart' as db;
import '../erp/fake_erp_api.dart';
import '../sync/sync_engine.dart';
import 'debug_settings.dart';

/// Demo controls: network simulation, mock location and local data actions.
///
/// Every switch writes through [debugSettingsProvider], which persists to the
/// database, so the fake ERP behaves the same after a restart.
class DebugScreen extends ConsumerWidget {
  /// Creates the demo controls screen.
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(debugSettingsProvider);
    final notifier = ref.read(debugSettingsProvider.notifier);
    final mock = settings.mockLocation;
    final failurePercent = (settings.failureRate * 100).round();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Demo controls')),
      drawer: const AppDrawer(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const _SectionHeader('Network'),
          SwitchListTile(
            key: const Key('debug-network-online'),
            title: const Text('ERP reachable'),
            subtitle: Text(
              settings.networkOnline
                  ? 'Calls go through with simulated latency'
                  : 'Offline: every ERP call fails like a dead network',
            ),
            value: settings.networkOnline,
            onChanged: (value) {
              notifier.setNetworkOnline(value);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Failure rate', style: theme.textTheme.bodyLarge),
                    Text(
                      '$failurePercent%',
                      key: const Key('debug-failure-rate-label'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
                Slider(
                  key: const Key('debug-failure-rate'),
                  value: settings.failureRate,
                  divisions: 20,
                  label: '$failurePercent%',
                  onChanged: (value) {
                    notifier.setFailureRate(value);
                  },
                ),
                Text(
                  'Share of ERP calls that fail with a simulated 5xx error',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          SwitchListTile(
            key: const Key('debug-timeout-after-commit'),
            title: const Text('Timeout after commit'),
            subtitle: const Text(
              'The ERP saves the order, then the reply times out. Retrying '
              'must return the same order number, not create a duplicate.',
            ),
            value: settings.timeoutAfterCommit,
            onChanged: (value) {
              notifier.setTimeoutAfterCommit(value);
            },
          ),
          const Divider(),
          const _SectionHeader('Location'),
          ListTile(
            leading: Icon(
              mock == null ? Icons.my_location : Icons.pin_drop_outlined,
            ),
            title: const Text('Current fix'),
            subtitle: Text(
              mock == null
                  ? 'Real GPS'
                  : 'Mock: ${mock.lat.toStringAsFixed(5)}, '
                        '${mock.lng.toStringAsFixed(5)}',
              key: const Key('debug-current-fix'),
            ),
          ),
          ListTile(
            key: const Key('debug-teleport-dealer'),
            leading: const Icon(Icons.storefront_outlined),
            title: const Text('Teleport to dealer…'),
            subtitle: const Text('Check in from anywhere in the world'),
            onTap: () => _teleportToDealer(context, ref, offsetKm: 0),
          ),
          ListTile(
            key: const Key('debug-teleport-3km'),
            leading: const Icon(Icons.social_distance_outlined),
            title: const Text('Teleport 3 km away from…'),
            subtitle: const Text('Demonstrates the too-far check-in rejection'),
            onTap: () => _teleportToDealer(context, ref, offsetKm: 3),
          ),
          ListTile(
            key: const Key('debug-use-real-gps'),
            leading: const Icon(Icons.gps_fixed),
            title: const Text('Use real GPS'),
            enabled: mock != null,
            onTap: () {
              notifier.setMockLocation(null);
            },
          ),
          const Divider(),
          const _SectionHeader('Data'),
          ListTile(
            key: const Key('debug-sync-now'),
            leading: const Icon(Icons.sync),
            title: const Text('Sync now'),
            subtitle: const Text('Push the outbox, then pull master data'),
            onTap: () => _syncNow(context, ref),
          ),
          ListTile(
            key: const Key('debug-reset-demo'),
            leading: Icon(Icons.delete_forever, color: theme.colorScheme.error),
            title: Text(
              'Reset demo data',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            subtitle: const Text(
              'Deletes local orders and master data, then repulls seed data',
            ),
            onTap: () => _resetDemoData(context, ref),
          ),
        ],
      ),
    );
  }

  /// Opens a dealer picker and moves the mock fix to that dealer.
  ///
  /// [offsetKm] > 0 places the point that many kilometres north instead, so
  /// the 200 m check-in fence rejects it with a clear distance message.
  Future<void> _teleportToDealer(
    BuildContext context,
    WidgetRef ref, {
    required int offsetKm,
  }) async {
    final dealer = await _pickDealer(context, ref);
    if (dealer == null || !context.mounted) {
      return;
    }
    final lat = dealer.lat;
    final lng = dealer.lng;
    if (lat == null || lng == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${dealer.name} has no coordinates in SAP')),
      );
      return;
    }
    // One degree of latitude is about 111.195 km everywhere on Earth.
    final mockLat = offsetKm == 0 ? lat : lat + offsetKm * 1000 / 111195.0;
    await ref.read(debugSettingsProvider.notifier).setMockLocation((
      lat: mockLat,
      lng: lng,
    ));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            offsetKm == 0
                ? 'Teleported to ${dealer.name}'
                : 'Teleported $offsetKm km north of ${dealer.name}',
          ),
        ),
      );
    }
  }

  /// Shows all dealers from the local database in a bottom sheet.
  Future<Dealer?> _pickDealer(BuildContext context, WidgetRef ref) async {
    final dealers = await ref
        .read(dealerRepositoryProvider)
        .watchDealers()
        .first;
    if (!context.mounted) {
      return null;
    }
    if (dealers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No dealers on this device yet')),
      );
      return null;
    }
    return showModalBottomSheet<Dealer>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final height = MediaQuery.sizeOf(context).height * 0.7;
        return SizedBox(
          height: height,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Choose a dealer',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  itemCount: dealers.length,
                  separatorBuilder: (context, index) =>
                      const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final dealer = dealers[index];
                    final area = dealer.area;
                    return ListTile(
                      key: Key('debug-dealer-${dealer.dealerId}'),
                      title: Text(dealer.name),
                      subtitle: Text(
                        '${dealer.dealerId}${area == null ? '' : ' • $area'}',
                      ),
                      onTap: () => Navigator.of(context).pop(dealer),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final report = await ref.read(syncEngineProvider).syncNow();
    if (!context.mounted) {
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(_syncSummary(report))));
  }

  Future<void> _resetDemoData(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset demo data?'),
        content: const Text(
          'Deletes every order, visit, payment, dealer and product on this '
          'device and clears the sync queue. The demo controls are kept, and '
          'the seed master data is pulled again afterwards.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('debug-reset-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(db.appDatabaseProvider)
          .resetDemoData(keepSyncMetaKey: DebugSettings.storageKey);
      // The fake ERP keeps orders in memory; forget them too so the session
      // starts from the same seed data as the database.
      final erp = ref.read(erpApiProvider);
      if (erp is FakeErpApi) {
        erp.reset();
      }
      final report = await ref.read(syncEngineProvider).syncNow();
      messenger.showSnackBar(
        SnackBar(content: Text('Demo data reset. ${_syncSummary(report)}')),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('Reset failed: $error')));
    }
  }
}

/// One-line result summary for the sync SnackBars.
String _syncSummary(SyncReport report) {
  final parts = <String>[
    '${report.pushed} pushed',
    if (report.failed > 0) '${report.failed} retrying',
    if (report.rejected > 0) '${report.rejected} rejected',
    report.pulled ? 'master data refreshed' : 'pull skipped',
  ];
  final error = report.error;
  return 'Sync: ${parts.join(', ')}${error == null ? '' : ' — $error'}';
}

/// Small caption that groups the controls of one area.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}
