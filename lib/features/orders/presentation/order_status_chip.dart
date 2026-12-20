import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date.dart';
import '../domain/order.dart';

/// Coloured label showing where an order is in the sync lifecycle.
///
/// The retry variant also shows the next attempt time from the outbox, and a
/// rejection shows the ERP's reason under the chip.
class OrderStatusChip extends StatelessWidget {
  /// Creates the chip; [attempts] and [nextAttemptAt] come from the outbox.
  const OrderStatusChip({
    super.key,
    required this.order,
    this.attempts = 0,
    this.nextAttemptAt,
  });

  /// Order whose status is rendered.
  final Order order;

  /// Push attempts recorded on the order's outbox entry.
  final int attempts;

  /// When the outbox will retry, for `retrying` orders.
  final DateTime? nextAttemptAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = switch (order.status) {
      OrderStatus.pending => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      OrderStatus.syncing => (Colors.blue.shade100, Colors.blue.shade900),
      OrderStatus.synced => (Colors.green.shade100, Colors.green.shade900),
      OrderStatus.retrying => (Colors.amber.shade100, Colors.amber.shade900),
      OrderStatus.rejected => (colors.errorContainer, colors.onErrorContainer),
    };
    final reason = order.rejectionReason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (order.status == OrderStatus.syncing) ...[
                SizedBox(
                  height: 10,
                  width: 10,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: foreground,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Text(
                _label(),
                style: theme.textTheme.labelSmall?.copyWith(color: foreground),
              ),
            ],
          ),
        ),
        if (order.status == OrderStatus.rejected &&
            reason != null &&
            reason.isNotEmpty) ...[
          const SizedBox(height: 2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Text(
              reason,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ),
        ],
      ],
    );
  }

  String _label() {
    final erpNumber = order.erpOrderNumber;
    return switch (order.status) {
      OrderStatus.pending => 'Pending',
      OrderStatus.syncing => 'Syncing',
      OrderStatus.synced =>
        erpNumber == null || erpNumber.isEmpty ? 'Synced' : 'VBELN $erpNumber',
      OrderStatus.retrying => _retryLabel(),
      OrderStatus.rejected => 'Rejected',
    };
  }

  String _retryLabel() {
    final at = nextAttemptAt;
    final attemptLabel = attempts > 0 ? 'Retrying #$attempts' : 'Retrying';
    if (at == null) {
      return attemptLabel;
    }
    return '$attemptLabel · next try ${formatClockTimeWithSeconds(at)}';
  }
}
