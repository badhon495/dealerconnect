import 'package:material_ui/material_ui.dart';

import '../../../core/utils/money.dart';
import '../domain/dealer.dart';

/// Credit utilisation bar shown on the dealer list and the detail screen.
///
/// Turns the theme's error colour once the dealer has used more than 90% of
/// their limit, so a rep sees who is close to a credit-limit rejection.
class CreditUsageBar extends StatelessWidget {
  /// Creates the bar for [dealer].
  const CreditUsageBar({super.key, required this.dealer});

  /// Dealer whose outstanding balance and limit are visualised.
  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final highUsage = dealer.creditUsage > 0.9;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          // The text below says the same; the bar's own semantics would make a
          // screen reader announce the whole dealer row as a progress bar.
          child: ExcludeSemantics(
            child: LinearProgressIndicator(
              value: dealer.creditUsage,
              minHeight: 6,
              color: highUsage ? colors.error : colors.primary,
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${formatPaisa(dealer.outstandingPaisa)} of '
          '${formatPaisa(dealer.creditLimitPaisa)} used',
          style: theme.textTheme.bodySmall?.copyWith(
            color: highUsage ? colors.error : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
