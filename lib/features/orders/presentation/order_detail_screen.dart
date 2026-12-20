import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/sync_status_action.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../data/order_repository_impl.dart';
import '../domain/order.dart';
import '../domain/order_summary.dart';
import 'order_status_chip.dart';

/// One order with dealer name and outbox attempt; `null` data means unknown id.
final orderSummaryProvider = StreamProvider.family<OrderSummary?, String>(
  (ref, orderId) =>
      ref.watch(orderRepositoryProvider).watchOrderSummary(orderId),
  isAutoDispose: true,
);

/// The order that replaced this one after a resubmission, if any.
final orderReplacementProvider = StreamProvider.family<Order?, String>(
  (ref, orderId) =>
      ref.watch(orderRepositoryProvider).watchReplacementFor(orderId),
  isAutoDispose: true,
);

/// Full order view: header, sync status, lines and the resubmit action.
class OrderDetailScreen extends ConsumerWidget {
  /// Creates the detail screen for [orderId] (the clientOrderId).
  const OrderDetailScreen({super.key, required this.orderId});

  /// Device-generated order id shown on this screen.
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderAsync = ref.watch(orderSummaryProvider(orderId));
    final summary = orderAsync.value;
    return Scaffold(
      appBar: AppBar(
        // A deep link or web refresh leaves nothing to pop.
        leading: context.canPop()
            ? null
            : BackButton(onPressed: () => context.go('/orders')),
        title: const Text('Order'),
        actions: const [SyncStatusAction()],
      ),
      body: _buildBody(context, ref, orderAsync, summary),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<OrderSummary?> orderAsync,
    OrderSummary? summary,
  ) {
    if (summary == null) {
      if (orderAsync.hasError) {
        return Center(
          child: ErrorRetryView(
            message: 'Could not load this order from this device.',
            onRetry: () => ref.invalidate(orderSummaryProvider(orderId)),
          ),
        );
      }
      if (orderAsync.hasValue) {
        return const Center(
          child: EmptyView(message: 'Order not found', icon: Icons.search_off),
        );
      }
      return const LoadingView();
    }

    final order = summary.order;
    final replacement = ref.watch(orderReplacementProvider(orderId)).value;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _OrderHeaderCard(summary: summary),
        const SizedBox(height: 12),
        _OrderLinesCard(order: order),
        if (order.status == OrderStatus.rejected) ...[
          const SizedBox(height: 12),
          _RejectedCard(order: order),
        ],
        if (order.replacesOrderId != null) ...[
          const SizedBox(height: 8),
          _OrderLink(
            key: const Key('order-replaces-link'),
            label: 'Replaces order ${shortOrderId(order.replacesOrderId!)}',
            onTap: () => context.push('/orders/${order.replacesOrderId}'),
          ),
        ],
        if (replacement != null) ...[
          const SizedBox(height: 8),
          _OrderLink(
            key: const Key('order-resubmitted-link'),
            label: 'Resubmitted as ${shortOrderId(replacement.clientOrderId)}',
            onTap: () => context.push('/orders/${replacement.clientOrderId}'),
          ),
        ],
      ],
    );
  }
}

/// Dealer, status chip, ERP number, created time and total.
class _OrderHeaderCard extends StatelessWidget {
  const _OrderHeaderCard({required this.summary});

  final OrderSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = summary.order;
    final vbeln = order.erpOrderNumber;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        summary.dealerName,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Dealer ${order.dealerId}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                OrderStatusChip(
                  order: order,
                  attempts: summary.attempts,
                  nextAttemptAt: summary.nextAttemptAt,
                ),
              ],
            ),
            const Divider(height: 24),
            _DetailRow(
              label: 'VBELN',
              value: vbeln == null || vbeln.isEmpty
                  ? 'Not assigned yet'
                  : vbeln,
            ),
            _DetailRow(
              label: 'Created',
              value:
                  '${formatShortDate(order.createdAt)} '
                  '${formatClockTime(order.createdAt)}',
            ),
            _DetailRow(label: 'Total', value: formatPaisa(order.totalPaisa)),
          ],
        ),
      ),
    );
  }
}

/// Label/value line with the value weighted.
class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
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
            ),
          ),
        ],
      ),
    );
  }
}

/// The order's product lines with quantity, price and line total.
class _OrderLinesCard extends StatelessWidget {
  const _OrderLinesCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Lines', style: theme.textTheme.titleMedium),
            ),
            if (order.lines.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No lines stored for this order'),
              )
            else
              for (final line in order.lines)
                ListTile(
                  dense: true,
                  title: Text(line.productName),
                  subtitle: Text(
                    '${line.sku} · ${line.quantity} × '
                    '${formatPaisa(line.unitPricePaisa)}',
                  ),
                  trailing: Text(
                    formatPaisa(line.lineTotalPaisa),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Why the ERP rejected the order, plus the resubmit action.
class _RejectedCard extends StatelessWidget {
  const _RejectedCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final reason = order.rejectionReason ?? 'No reason was given by the ERP.';
    return Card(
      key: const Key('order-rejected-card'),
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, color: colors.onErrorContainer),
                const SizedBox(width: 8),
                Text(
                  'Rejected by the ERP',
                  style: TextStyle(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(reason, style: TextStyle(color: colors.onErrorContainer)),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('order-edit-resubmit'),
              onPressed: () => context.push(
                '/orders/new?dealerId=${Uri.encodeQueryComponent(order.dealerId)}'
                '&from=${Uri.encodeQueryComponent(order.clientOrderId)}',
              ),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit & resubmit'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tappable link between an order and its replacement.
class _OrderLink extends StatelessWidget {
  const _OrderLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.link),
      label: Text(label),
    );
  }
}
