import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/auth_controller.dart';

/// App-wide navigation drawer shared by the main screens.
class AppDrawer extends ConsumerWidget {
  /// Creates the drawer.
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DealerConnect', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Field sales for the paint trade',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Dealers'),
              onTap: () => _go(context, '/dealers'),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Orders'),
              onTap: () => _go(context, '/orders'),
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart_outlined),
              title: const Text('Reports'),
              onTap: () => _go(context, '/reports'),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('Demo controls'),
              onTap: () => _go(context, '/debug'),
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Log out'),
              onTap: () {
                // Close first: the router swaps this screen out on sign-out.
                Navigator.of(context).pop();
                ref.read(authControllerProvider.notifier).logout();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Closes the drawer and navigates to [location].
  void _go(BuildContext context, String location) {
    Navigator.of(context).pop();
    final router = GoRouter.of(context);
    if (router.state.matchedLocation != location) {
      router.go(location);
    }
  }
}
