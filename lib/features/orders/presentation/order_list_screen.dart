import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_drawer.dart';
import '../../../app/sync_status_action.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../data/order_repository_impl.dart';
import '../domain/order_summary.dart';
import 'order_status_chip.dart';

/// Every order with its dealer name and outbox attempt, newest first.
final orderSummariesProvider = StreamProvider<List<OrderSummary>>((ref) {
  return ref.watch(orderRepositoryProvider).watchOrderSummaries();
});

/// Order list with per-order sync status and pull-to-refresh.
class OrderListScreen extends ConsumerWidget {
  /// Creates the order list screen.
  const OrderListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(orderSummariesProvider);
    final lastSyncedAt = ref.watch(lastSyncedAtProvider).value;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Orders'),
        actions: const [SyncStatusAction()],
      ),
      drawer: const AppDrawer(),
      body: Column(
        children: [
          _LastSyncedLine(lastSyncedAt: lastSyncedAt),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => syncWithFeedback(context, ref),
              child: _buildBody(context, ref, orders),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<OrderSummary>> orders,
  ) {
    final list = orders.value;
    if (list == null) {
      return _scrollable(
        orders.hasError
            ? ErrorRetryView(
                message: 'Could not load orders from this device.',
                onRetry: () => ref.invalidate(orderSummariesProvider),
              )
            : const LoadingView(),
      );
    }
    if (list.isEmpty) {
      return _scrollable(
        const EmptyView(
          message: 'No orders yet',
          icon: Icons.receipt_long_outlined,
        ),
      );
    }
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: list.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final summary = list[index];
        final order = summary.order;
        return ListTile(
          key: Key('order-${order.clientOrderId}'),
          title: Text(summary.dealerName),
          subtitle: Text(
            '${formatPaisa(order.totalPaisa)} · '
            '${formatShortDate(order.createdAt)}',
          ),
          trailing: OrderStatusChip(
            order: order,
            attempts: summary.attempts,
            nextAttemptAt: summary.nextAttemptAt,
          ),
          onTap: () => context.push('/orders/${order.clientOrderId}'),
        );
      },
    );
  }

  /// Keeps loading and empty states pull-to-refreshable.
  Widget _scrollable(Widget child) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Padding(padding: const EdgeInsets.only(top: 96), child: child),
      ],
    );
  }
}

/// Small header line with the last successful pull time.
class _LastSyncedLine extends StatelessWidget {
  const _LastSyncedLine({required this.lastSyncedAt});

  final DateTime? lastSyncedAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final at = lastSyncedAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          Icon(Icons.sync, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            at == null
                ? 'Never synced'
                : 'Last synced ${formatShortDate(at)} · ${formatClockTime(at)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
