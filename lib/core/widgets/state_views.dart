import 'package:material_ui/material_ui.dart';

/// Centered spinner shown while a screen's first database value is loading.
class LoadingView extends StatelessWidget {
  /// Creates the loading view.
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

/// Empty state with a one-line hint about how to fill the screen.
class EmptyView extends StatelessWidget {
  /// Creates an empty state; [message] should tell the rep what to do next.
  const EmptyView({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  /// Text shown under the icon.
  final String message;

  /// Icon hinting at the kind of content that is missing.
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Error state with a Retry action, used when a local database stream fails.
class ErrorRetryView extends StatelessWidget {
  /// Creates an error view; [onRetry] usually invalidates the failed provider.
  const ErrorRetryView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  /// What went wrong, in the rep's words.
  final String message;

  /// Re-runs the failed query.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 40, color: theme.colorScheme.error),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
