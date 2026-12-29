import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/sync_status_action.dart';
import '../../../core/location/location_providers.dart';
import '../../../core/location/location_service.dart';
import '../../../core/payments/payment_gateway.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/utils/date.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/logger.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../../orders/data/order_repository_impl.dart';
import '../../orders/domain/order.dart';
import '../../payments/data/payment_repository_impl.dart';
import '../../payments/domain/payment.dart';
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

/// The dealer's payments, newest first, read from the local database.
final dealerPaymentsProvider = StreamProvider.family<List<Payment>, String>(
  (ref, dealerId) =>
      ref.watch(paymentRepositoryProvider).watchPaymentsForDealer(dealerId),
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
    final dealer = ref.watch(dealerDetailProvider(dealerId)).value;
    return Scaffold(
      appBar: AppBar(
        // Opened from a deep link or a web refresh there is nothing to pop.
        leading: context.canPop()
            ? null
            : BackButton(onPressed: () => context.go('/dealers')),
        title: Text(dealer?.name ?? 'Dealer'),
        actions: const [SyncStatusAction()],
      ),
      body: DealerDetailBody(dealerId: dealerId),
    );
  }
}

/// The detail content without a [Scaffold], so the wide split view can embed it
/// beside the dealer list.
class DealerDetailBody extends ConsumerWidget {
  /// Creates the embeddable detail body for [dealerId].
  const DealerDetailBody({super.key, required this.dealerId});

  /// SAP customer number (`KUNNR`) of the dealer to show.
  final String dealerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dealerAsync = ref.watch(dealerDetailProvider(dealerId));
    final dealer = dealerAsync.value;
    return _buildBody(context, ref, dealerAsync, dealer);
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
    final paymentsAsync = ref.watch(dealerPaymentsProvider(dealerId));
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
        const SizedBox(height: 24),
        Text('Recent payments', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        _RecentPayments(
          paymentsAsync: paymentsAsync,
          onRetry: () => ref.invalidate(dealerPaymentsProvider(dealerId)),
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

  /// Asks for an amount, runs the gateway, and only records on success.
  ///
  /// The payment row is written after the wallet confirms, so a cancelled or
  /// failed attempt leaves nothing behind.
  Future<void> _collectPayment() async {
    final dealer = widget.dealer;
    final amountPaisa = await showDialog<int>(
      context: context,
      builder: (_) => _PaymentAmountDialog(dealer: dealer),
    );
    if (amountPaisa == null || !mounted) {
      return;
    }

    final result = await ref
        .read(paymentGatewayProvider)
        .startPayment(
          context,
          amountPaisa: amountPaisa,
          dealerName: dealer.name,
        );
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    switch (result) {
      case PaymentSuccess(:final reference):
        try {
          await ref
              .read(paymentRepositoryProvider)
              .recordPayment(
                dealerId: dealer.dealerId,
                amountPaisa: amountPaisa,
                method: 'mobile_wallet',
                reference: reference,
              );
        } catch (error, stackTrace) {
          log('Recording payment failed: $error\n$stackTrace');
          messenger.showSnackBar(
            const SnackBar(content: Text('Could not save the payment')),
          );
          return;
        }
        if (!mounted) {
          return;
        }
        // Try to push right away; offline this just leaves the payment queued.
        unawaited(
          ref.read(syncEngineProvider).syncNow().catchError((Object error) {
            log('Sync after payment failed: $error');
            return const SyncReport();
          }),
        );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Payment of ${formatPaisa(amountPaisa)} recorded · $reference',
            ),
          ),
        );
      case PaymentCancelled():
        break;
      case PaymentFailed(:final message):
        messenger.showSnackBar(SnackBar(content: Text(message)));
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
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
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          key: const Key('dealer-collect-payment'),
          onPressed: _collectPayment,
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Collect payment'),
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
            onTap: () => context.push('/orders/${order.clientOrderId}'),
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

/// Asks for the amount to collect, in Taka, bounded by the outstanding.
class _PaymentAmountDialog extends StatefulWidget {
  const _PaymentAmountDialog({required this.dealer});

  final Dealer dealer;

  @override
  State<_PaymentAmountDialog> createState() => _PaymentAmountDialogState();
}

class _PaymentAmountDialogState extends State<_PaymentAmountDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final int paisa;
    try {
      // The app prints amounts as 10,000.50, so accept them typed that way.
      paisa = parseTakaToPaisa(_controller.text.replaceAll(',', ''));
    } on FormatException {
      setState(() => _error = 'Enter an amount like 1250 or 1250.50');
      return;
    }
    if (paisa <= 0) {
      setState(() => _error = 'Amount must be more than zero');
      return;
    }
    if (paisa > widget.dealer.outstandingPaisa) {
      setState(
        () => _error =
            'Amount exceeds outstanding '
            '${formatPaisa(widget.dealer.outstandingPaisa)}',
      );
      return;
    }
    Navigator.of(context).pop(paisa);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Collect payment'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Outstanding ${formatPaisa(widget.dealer.outstandingPaisa)}'),
          const SizedBox(height: 12),
          TextField(
            key: const Key('payment-amount'),
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount (Taka)',
              prefixText: '৳ ',
              errorText: _error,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('payment-amount-confirm'),
          onPressed: _submit,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

/// Up to five newest payments of the dealer, with reference and sync status.
class _RecentPayments extends StatelessWidget {
  const _RecentPayments({required this.paymentsAsync, required this.onRetry});

  final AsyncValue<List<Payment>> paymentsAsync;
  final VoidCallback onRetry;

  /// Number of payments shown before the rep opens a full list.
  static const int maxPayments = 5;

  @override
  Widget build(BuildContext context) {
    final payments = paymentsAsync.value;
    if (payments == null) {
      if (paymentsAsync.hasError) {
        return ErrorRetryView(
          message: 'Could not load this dealer\'s payments.',
          onRetry: onRetry,
        );
      }
      return const Padding(padding: EdgeInsets.all(24), child: LoadingView());
    }
    if (payments.isEmpty) {
      return const EmptyView(
        message: 'No payments for this dealer yet',
        icon: Icons.payments_outlined,
      );
    }
    final recent = payments.take(maxPayments).toList(growable: false);
    return Column(
      children: [
        for (final payment in recent)
          ListTile(
            key: Key('dealer-payment-${payment.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(formatPaisa(payment.amountPaisa)),
            subtitle: Text(
              '${payment.reference ?? payment.method} · '
              '${formatShortDate(payment.createdAt)}',
            ),
            trailing: _PaymentStatusChip(status: payment.status),
          ),
      ],
    );
  }
}

/// Small coloured label showing where a payment is in the sync lifecycle.
class _PaymentStatusChip extends StatelessWidget {
  const _PaymentStatusChip({required this.status});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      PaymentStatus.pending => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      PaymentStatus.syncing => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      PaymentStatus.synced => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      PaymentStatus.retrying => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      PaymentStatus.rejected => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };
    final label = switch (status) {
      PaymentStatus.pending => 'Pending',
      PaymentStatus.syncing => 'Syncing',
      PaymentStatus.synced => 'Synced',
      PaymentStatus.retrying => 'Retrying',
      PaymentStatus.rejected => 'Rejected',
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
