import '../../../core/sync/sync_engine.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/logger.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/state_views.dart';
import '../../dealers/data/dealer_repository_impl.dart';
import '../../dealers/domain/dealer.dart';
import '../../products/data/product_repository_impl.dart';
import '../../products/presentation/product_picker.dart';
import '../../products/presentation/scan_screen.dart';
import '../data/order_repository_impl.dart';
import '../domain/order.dart';
import 'new_order_controller.dart';

/// Dealers offered when the screen opens without a `dealerId`.
final newOrderDealerOptionsProvider = StreamProvider<List<Dealer>>(
  (ref) => ref.watch(dealerRepositoryProvider).watchDealers(),
  isAutoDispose: true,
);

/// The dealer the order is being taken for; `null` data means unknown id.
final newOrderDealerProvider = StreamProvider.family<Dealer?, String>(
  (ref, dealerId) => ref.watch(dealerRepositoryProvider).watchDealer(dealerId),
  isAutoDispose: true,
);

/// Builds an order line by line, then saves it locally for the sync engine.
///
/// The cart lives in [NewOrderController]; this screen only renders it and
/// applies the soft credit-limit warning (the ERP is still the authority).
class NewOrderScreen extends ConsumerStatefulWidget {
  /// Creates the screen; [dealerId] and [fromOrderId] come from
  /// `/orders/new?dealerId=...&from=...`.
  const NewOrderScreen({super.key, this.dealerId, this.fromOrderId});

  /// Pre-selected dealer (`KUNNR`); `null` shows a dealer dropdown instead.
  final String? dealerId;

  /// Rejected order being edited; its lines preload the cart and the submitted
  /// order is linked to it as the replacement.
  final String? fromOrderId;

  @override
  ConsumerState<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends ConsumerState<NewOrderScreen> {
  final _skuController = TextEditingController();
  String? _selectedDealerId;
  String? _skuError;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedDealerId = widget.dealerId;
    final fromOrderId = widget.fromOrderId;
    if (fromOrderId != null) {
      // The cart provider is not readable safely before the first frame.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _preloadRejectedOrder(fromOrderId),
      );
    }
  }

  /// Copies the rejected order's lines into the cart so the rep edits rather
  /// than retypes them; the dealer is filled in if the link omitted it.
  Future<void> _preloadRejectedOrder(String orderId) async {
    final Order? order;
    try {
      order = await ref.read(orderRepositoryProvider).watchOrder(orderId).first;
    } catch (error) {
      log('Could not load order $orderId for editing: $error');
      return;
    }
    if (!mounted || order == null) {
      return;
    }
    setState(() => _selectedDealerId ??= order!.dealerId);
    ref.read(newOrderControllerProvider.notifier).loadLines(order.lines);
  }

  @override
  void dispose() {
    _skuController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the auto-disposed cart alive while the dealer is still loading,
    // otherwise lines preloaded for "Edit & resubmit" are dropped.
    ref.watch(newOrderControllerProvider);
    final selectedDealerId = _selectedDealerId;
    return Scaffold(
      appBar: AppBar(
        // A deep link or web refresh leaves nothing to pop.
        leading: context.canPop()
            ? null
            : BackButton(onPressed: () => context.go('/dealers')),
        title: const Text('New order'),
      ),
      body: selectedDealerId == null
          ? _buildDealerChooser()
          : _buildOrderForm(selectedDealerId),
    );
  }

  /// Dealer dropdown for the deep-link case where no dealer was passed.
  Widget _buildDealerChooser() {
    final dealers = ref.watch(newOrderDealerOptionsProvider);
    final list = dealers.value;
    if (list == null) {
      if (dealers.hasError) {
        return Center(
          child: ErrorRetryView(
            message: 'Could not load dealers from this device.',
            onRetry: () => ref.invalidate(newOrderDealerOptionsProvider),
          ),
        );
      }
      return const LoadingView();
    }
    if (list.isEmpty) {
      return const Center(
        child: EmptyView(
          message: 'No dealers yet — pull to refresh the dealer list first',
          icon: Icons.storefront_outlined,
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Choose the dealer for this order',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('new-order-dealer-dropdown'),
          initialValue: _selectedDealerId,
          decoration: const InputDecoration(
            labelText: 'Dealer',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final dealer in list)
              DropdownMenuItem(
                value: dealer.dealerId,
                child: Text(
                  '${dealer.name} (${dealer.dealerId})',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) => setState(() => _selectedDealerId = value),
        ),
      ],
    );
  }

  Widget _buildOrderForm(String dealerId) {
    final dealerAsync = ref.watch(newOrderDealerProvider(dealerId));
    final dealer = dealerAsync.value;
    if (dealer == null) {
      if (dealerAsync.hasError) {
        return Center(
          child: ErrorRetryView(
            message: 'Could not load this dealer from this device.',
            onRetry: () => ref.invalidate(newOrderDealerProvider(dealerId)),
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

    final theme = Theme.of(context);
    final cart = ref.watch(newOrderControllerProvider);
    final totalPaisa = cart.totalPaisa;
    final overByPaisa =
        dealer.outstandingPaisa + totalPaisa - dealer.creditLimitPaisa;
    final exceedsCredit = totalPaisa > 0 && overByPaisa > 0;

    final fromOrderId = widget.fromOrderId;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (fromOrderId != null) ...[
          _ResubmitBanner(orderId: fromOrderId),
          const SizedBox(height: 12),
        ],
        _DealerSummaryCard(dealer: dealer),
        const SizedBox(height: 12),
        _buildAddLineCard(),
        const SizedBox(height: 16),
        Text('Order lines', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (cart.isEmpty)
          const EmptyView(
            message: 'No lines yet — pick a product, scan, or type a SKU',
            icon: Icons.shopping_cart_outlined,
          )
        else
          for (final line in cart.lines) _OrderLineCard(line: line),
        if (exceedsCredit) ...[
          const SizedBox(height: 12),
          _CreditWarningCard(exceedsByPaisa: overByPaisa),
        ],
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Order total', style: theme.textTheme.titleMedium),
            Text(
              formatPaisa(totalPaisa),
              key: const Key('new-order-total'),
              style: theme.textTheme.titleLarge,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Saved on this device first — it syncs to the ERP when you are online.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('new-order-submit'),
          onPressed: cart.isEmpty || _submitting ? null : () => _submit(dealer),
          icon: _submitting
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.cloud_upload_outlined),
          label: Text(_submitting ? 'Saving…' : 'Submit order'),
        ),
      ],
    );
  }

  Widget _buildAddLineCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('new-order-sku-field'),
                    controller: _skuController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _addBySku(),
                    decoration: InputDecoration(
                      labelText: 'Enter SKU',
                      hintText: 'e.g. DC-EXT-001',
                      errorText: _skuError,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('new-order-add-sku'),
                  onPressed: _addBySku,
                  child: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('new-order-add-product'),
                    onPressed: _pickProduct,
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('Add product'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('new-order-scan'),
                    onPressed: _scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addBySku() async {
    final sku = _skuController.text.trim();
    if (sku.isEmpty) {
      setState(() => _skuError = 'Enter a SKU first');
      return;
    }
    final product = await ref.read(productRepositoryProvider).findBySku(sku);
    if (!mounted) {
      return;
    }
    if (product == null) {
      setState(() => _skuError = 'Unknown product $sku');
      return;
    }
    ref.read(newOrderControllerProvider.notifier).addProduct(product);
    _skuController.clear();
    setState(() => _skuError = null);
  }

  Future<void> _pickProduct() async {
    final product = await showProductPicker(context);
    if (product == null || !mounted) {
      return;
    }
    ref.read(newOrderControllerProvider.notifier).addProduct(product);
  }

  Future<void> _scan() async {
    final scanned = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (context) => const ScanScreen()));
    if (scanned == null || !mounted) {
      return;
    }
    // The scan screen returns the raw payload; our labels encode the SKU.
    final product = await ref
        .read(productRepositoryProvider)
        .findBySku(scanned);
    if (!mounted) {
      return;
    }
    if (product == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Unknown product $scanned')));
      return;
    }
    ref.read(newOrderControllerProvider.notifier).addProduct(product);
  }

  Future<void> _submit(Dealer dealer) async {
    final lines = ref.read(newOrderControllerProvider).lines;
    if (lines.isEmpty || _submitting) {
      return;
    }
    setState(() => _submitting = true);
    try {
      final order = await ref
          .read(orderRepositoryProvider)
          .placeOrder(
            dealerId: dealer.dealerId,
            lines: lines,
            replacesOrderId: widget.fromOrderId,
          );
      // Try to push right away; offline this just leaves the order queued.
      unawaited(
        ref.read(syncEngineProvider).syncNow().catchError((Object error) {
          log('Sync after placing order failed: $error');
          return const SyncReport();
        }),
      );
      if (!mounted) {
        return;
      }
      ref.read(newOrderControllerProvider.notifier).clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Order saved — will sync when online')),
      );
      // Replace (not go): routes are flat, so `go` would drop the dealer
      // screen and Android's back button would then close the app.
      context.pushReplacement('/orders/${order.clientOrderId}');
    } catch (error, stackTrace) {
      log('Could not save the order: $error\n$stackTrace');
      if (!mounted) {
        return;
      }
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the order — try again')),
      );
    }
  }
}

/// Hint that this cart started from a rejected order.
class _ResubmitBanner extends StatelessWidget {
  const _ResubmitBanner({required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const Key('new-order-resubmit-banner'),
      color: colors.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.edit_outlined, color: colors.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Replaces order ${shortOrderId(orderId)} — '
                'the original stays in history.',
                style: TextStyle(color: colors.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dealer name, number and the credit still available for this order.
class _DealerSummaryCard extends StatelessWidget {
  const _DealerSummaryCard({required this.dealer});

  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final availablePaisa = dealer.availableCreditPaisa;
    final area = dealer.area;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(dealer.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 2),
            Text(
              'Dealer ${dealer.dealerId}${area == null ? '' : ' • $area'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Available credit', style: theme.textTheme.bodyMedium),
                Text(
                  formatPaisa(availablePaisa),
                  key: const Key('new-order-available-credit'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: availablePaisa < 0 ? theme.colorScheme.error : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// One cart line: product, unit price, quantity stepper and line total.
class _OrderLineCard extends ConsumerWidget {
  const _OrderLineCard({required this.line});

  final OrderLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final controller = ref.read(newOrderControllerProvider.notifier);
    // Read live rather than stored on the line, so a sync updates it.
    final product = ref
        .watch(productListProvider(''))
        .value
        ?.where((product) => product.sku == line.sku)
        .firstOrNull;
    final stock = product?.stock;
    final exceedsStock = stock != null && line.quantity > stock;
    return Card(
      key: Key('new-order-line-${line.sku}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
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
                      Text(line.productName, style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 2),
                      Text(
                        '${line.sku} • ${formatPaisa(line.unitPricePaisa)} each',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (product != null)
                        Text(
                          exceedsStock
                              ? '${product.stockLabel} — the rest will be '
                                    'backordered'
                              : product.stockLabel,
                          key: Key('new-order-stock-${line.sku}'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: exceedsStock
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('new-order-remove-${line.sku}'),
                  tooltip: 'Remove line',
                  onPressed: () => controller.remove(line.sku),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            Row(
              children: [
                IconButton(
                  key: Key('new-order-decrement-${line.sku}'),
                  tooltip: 'Decrease quantity',
                  onPressed: line.quantity > 1
                      ? () => controller.decrement(line.sku)
                      : null,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 32,
                  child: Text(
                    '${line.quantity}',
                    key: Key('new-order-quantity-${line.sku}'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: Key('new-order-increment-${line.sku}'),
                  tooltip: 'Increase quantity',
                  onPressed: () => controller.increment(line.sku),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                Text(
                  formatPaisa(line.lineTotalPaisa),
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Soft, client-side credit warning: the ERP is still the authority.
class _CreditWarningCard extends StatelessWidget {
  const _CreditWarningCard({required this.exceedsByPaisa});

  /// How far outstanding + order total goes past the credit limit.
  final int exceedsByPaisa;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      key: const Key('new-order-credit-warning'),
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: colors.onErrorContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'This order exceeds available credit by '
                '${formatPaisa(exceedsByPaisa)}. '
                'The ERP will likely reject it.',
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
