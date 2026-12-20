import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/sync_status_action.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/data/order_repository_impl.dart';
import '../../orders/domain/order.dart';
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _DealerInfoCard(dealer: dealer),
        const SizedBox(height: 12),
        _DealerCreditCard(dealer: dealer),
        const SizedBox(height: 16),
        _DealerActions(dealer: dealer),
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
class _DealerActions extends StatelessWidget {
  const _DealerActions({required this.dealer});

  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('dealer-check-in'),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Coming in Phase 4')),
              );
            },
            icon: const Icon(Icons.location_on_outlined),
            label: const Text('Check in'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton.icon(
            key: const Key('dealer-new-order'),
            onPressed: () => context.push(
              '/orders/new?dealerId=${Uri.encodeQueryComponent(dealer.dealerId)}',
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
