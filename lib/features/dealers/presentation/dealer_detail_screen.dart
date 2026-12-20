import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/sync_status_action.dart';
import '../../../core/location/location_providers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/data/order_repository_impl.dart';
import '../../orders/domain/order.dart';
import '../../visits/data/visit_repository_impl.dart';
import '../../visits/domain/check_in_result.dart';
import '../../visits/domain/visit.dart';
import '../data/dealer_repository_impl.dart';
import '../domain/dealer.dart';
import 'credit_usage_bar.dart';

/// Dealer row for the detail screen; `null` data means the id is unknown.
final dealerDetailProvider = StreamProvider.family<Dealer?, String>(
  (ref, dealerId) => ref.watch(dealerRepositoryProvider).watchDealer(dealerId),
  isAutoDispose: true,
);

/// The dealer's orders, newest first, read from the local database.
final dealerOrdersProvider = StreamProvider.family<List<Order>, String>(
  (ref, dealerId) =>
      ref.watch(orderRepositoryProvider).watchOrdersForDealer(dealerId),
  isAutoDispose: true,
);

/// The dealer's check-ins, newest first, read from the local database.
final dealerVisitsProvider = StreamProvider.family<List<Visit>, String>(
  (ref, dealerId) =>
      ref.watch(visitRepositoryProvider).watchVisitsForDealer(dealerId),
  isAutoDispose: true,
);

/// Dealer detail: info, credit usage, recent orders and the field actions.
class DealerDetailScreen extends ConsumerWidget {
  /// Creates the detail screen for [dealerId].
  const DealerDetailScreen({super.key, required this.dealerId});

  /// SAP customer number (`KUNNR`) of the dealer to show.
  final String dealerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dealerAsync = ref.watch(dealerDetailProvider(dealerId));
    final dealer = dealerAsync.value;
    return Scaffold(
      appBar: AppBar(
        // Opened from a deep link or a web refresh there is nothing to pop.
        leading: context.canPop()
            ? null
            : BackButton(onPressed: () => context.go('/dealers')),
        title: Text(dealer?.name ?? 'Dealer'),
        actions: const [SyncStatusAction()],
      ),
      body: _buildBody(context, ref, dealerAsync, dealer),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<Dealer?> dealerAsync,
    Dealer? dealer,
  ) {
    if (dealer == null) {
      if (dealerAsync.hasError) {
        return Center(
          child: ErrorRetryView(
            message: 'Could not load this dealer from this device.',
            onRetry: () => ref.invalidate(dealerDetailProvider(dealerId)),
          ),
        );
      }
      if (dealerAsync.hasValue) {
        return const Center(
          child: EmptyView(message: 'Dealer not found', icon: Icons.search_off),
        );
      }
      return const LoadingView();
    }

    final ordersAsync = ref.watch(dealerOrdersProvider(dealerId));
    final visits = ref.watch(dealerVisitsProvider(dealerId)).value;
    final lastVisit = visits == null || visits.isEmpty ? null : visits.first;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _DealerInfoCard(dealer: dealer),
        const SizedBox(height: 12),
        _DealerCreditCard(dealer: dealer),
        const SizedBox(height: 16),
        _DealerActions(dealer: dealer),
        if (lastVisit != null) ...[
          const SizedBox(height: 8),
          Text(
            'Last visit ${formatShortDate(lastVisit.checkedInAt)} '
            '${formatClockTime(lastVisit.checkedInAt)} · ${lastVisit.status.name}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text('Recent orders', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _RecentOrders(
          ordersAsync: ordersAsync,
          onRetry: () => ref.invalidate(dealerOrdersProvider(dealerId)),
        ),
      ],
    );
  }
}

/// Name, dealer number, area and coordinates.
class _DealerInfoCard extends StatelessWidget {
  const _DealerInfoCard({required this.dealer});

  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lat = dealer.lat;
    final lng = dealer.lng;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(dealer.name, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Dealer ${dealer.dealerId}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              dealer.area ?? 'No area on record',
              style: theme.textTheme.bodyMedium,
            ),
            if (lat != null && lng != null) ...[
              const SizedBox(height: 2),
              Text(
                '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Credit usage bar plus the three money figures the rep asks about.
class _DealerCreditCard extends StatelessWidget {
  const _DealerCreditCard({required this.dealer});

  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final available = dealer.availableCreditPaisa;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Credit usage', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            CreditUsageBar(dealer: dealer),
            const SizedBox(height: 12),
            _MoneyRow(
              label: 'Outstanding',
              value: formatPaisa(dealer.outstandingPaisa),
            ),
            _MoneyRow(
              label: 'Credit limit',
              value: formatPaisa(dealer.creditLimitPaisa),
            ),
            _MoneyRow(
              label: 'Available credit',
              value: formatPaisa(available),
              valueColor: available < 0 ? colors.error : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Check in" and "New order" actions for the dealer.
///
/// Check-in is geofenced: the button asks the location service for a fix and
/// only writes a visit within [checkInRadiusMeters] of the dealer.
class _DealerActions extends ConsumerStatefulWidget {
  const _DealerActions({required this.dealer});

  final Dealer dealer;

  @override
  ConsumerState<_DealerActions> createState() => _DealerActionsState();
}

class _DealerActionsState extends ConsumerState<_DealerActions> {
  bool _checkingIn = false;

  Future<void> _checkIn() async {
    if (_checkingIn) {
      return;
    }
    setState(() => _checkingIn = true);
    try {
      final result = await ref
          .read(visitRepositoryProvider)
          .checkIn(widget.dealer);
      if (!mounted) {
        return;
      }
      _showResult(result);
    } catch (error, stackTrace) {
      log('Check-in failed: $error\n$stackTrace');
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check-in failed — try again')),
      );
    } finally {
      if (mounted) {
        setState(() => _checkingIn = false);
      }
    }
  }

  void _showResult(CheckInResult result) {
    final messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case CheckInAccepted(:final visit):
        // Try to push right away; offline this just leaves the visit queued.
        unawaited(
          ref.read(syncEngineProvider).syncNow().catchError((Object error) {
            log('Sync after check-in failed: $error');
            return const SyncReport();
          }),
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Checked in (${formatDistance(visit.distanceM ?? 0)} from dealer)',
            ),
          ),
        );
      case CheckInTooFar(:final distanceM):
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'You are ${formatDistance(distanceM)} from this dealer — '
              'move within ${formatDistance(checkInRadiusMeters)} to check in',
            ),
          ),
        );
      case CheckInNoLocation(:final location):
        _showLocationProblem(messenger, location);
      case CheckInDealerHasNoCoordinates():
        messenger.showSnackBar(
          const SnackBar(
            content: Text('This dealer has no coordinates on record'),
          ),
        );
    }
  }

  void _showLocationProblem(
    ScaffoldMessengerState messenger,
    LocationResult location,
  ) {
    switch (location) {
      case LocationPermissionDenied():
        messenger.showSnackBar(
          const SnackBar(content: Text('Location permission denied')),
        );
      case LocationPermissionDeniedForever():
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Location permission is blocked'),
            action: SnackBarAction(
              label: 'Open settings',
              onPressed: () {
                unawaited(ref.read(locationServiceProvider).openSettings());
              },
            ),
          ),
        );
      case LocationServiceDisabled():
        messenger.showSnackBar(
          const SnackBar(content: Text('Location services are off')),
        );
      case LocationUnavailable(:final message):
        messenger.showSnackBar(SnackBar(content: Text(message)));
      case LocationFix():
        messenger.showSnackBar(
          const SnackBar(content: Text('No location available')),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('dealer-check-in'),
            onPressed: _checkingIn ? null : _checkIn,
            icon: _checkingIn
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.location_on_outlined),
            label: Text(_checkingIn ? 'Checking in…' : 'Check in'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: const Key('dealer-new-order'),
            onPressed: () => context.push(
              '/orders/new?dealerId=${Uri.encodeQueryComponent(widget.dealer.dealerId)}',
            ),
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('New order'),
          ),
        ),
      ],
    );
  }
}

/// Up to five newest orders of the dealer, with status, total and date.
class _RecentOrders extends StatelessWidget {
  const _RecentOrders({required this.ordersAsync, required this.onRetry});

  final AsyncValue<List<Order>> ordersAsync;
  final VoidCallback onRetry;

  /// Number of orders shown before the rep opens the full order list.
  static const int maxOrders = 5;

  @override
  Widget build(BuildContext context) {
    final orders = ordersAsync.value;
    if (orders == null) {
      if (ordersAsync.hasError) {
        return ErrorRetryView(
          message: 'Could not load this dealer\'s orders.',
          onRetry: onRetry,
        );
      }
      return const Padding(padding: EdgeInsets.all(24), child: LoadingView());
    }
    if (orders.isEmpty) {
      return const EmptyView(
        message: 'No orders for this dealer yet',
        icon: Icons.receipt_long_outlined,
      );
    }
    final recent = orders.take(maxOrders).toList(growable: false);
    return Column(
      children: [
        for (final order in recent)
          ListTile(
            key: Key('dealer-order-${order.clientOrderId}'),
            contentPadding: EdgeInsets.zero,
            title: Text(formatPaisa(order.totalPaisa)),
            subtitle: Text(formatShortDate(order.createdAt)),
            trailing: _OrderStatusChip(order: order),
          ),
      ],
    );
  }
}

/// Small coloured label showing where an order is in the sync lifecycle.
class _OrderStatusChip extends StatelessWidget {
  const _OrderStatusChip({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (order.status) {
      OrderStatus.pending => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      OrderStatus.syncing => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      OrderStatus.synced => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      OrderStatus.retrying => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      OrderStatus.rejected => (colors.errorContainer, colors.onErrorContainer),
    };
    final erpNumber = order.erpOrderNumber;
    final label = switch (order.status) {
      OrderStatus.pending => 'Pending',
      OrderStatus.syncing => 'Syncing',
      OrderStatus.synced =>
        erpNumber == null || erpNumber.isEmpty ? 'Synced' : 'Synced $erpNumber',
      OrderStatus.retrying => 'Retrying',
      OrderStatus.rejected => 'Rejected',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground),
      ),
    );
  }
}
