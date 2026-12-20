import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// A temporary placeholder page shown at a route until the real feature
/// screen is implemented.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.label});

  /// Short label describing the route; shown in the page body.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(body: Center(child: Text(label)));
  }
}

/// Creates the app's [GoRouter] with a placeholder page for every planned
/// route (Phase 0 only; the real screens land in later phases).
GoRouter createGoRouter() {
  return GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const PlaceholderScreen(label: 'Login'),
      ),
      GoRoute(
        path: '/dealers',
        builder: (context, state) => const PlaceholderScreen(label: 'Dealers'),
      ),
      GoRoute(
        path: '/dealers/:id',
        builder: (context, state) =>
            const PlaceholderScreen(label: 'Dealer detail'),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const PlaceholderScreen(label: 'Orders'),
      ),
      GoRoute(
        path: '/orders/new',
        builder: (context, state) =>
            const PlaceholderScreen(label: 'New order'),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) =>
            const PlaceholderScreen(label: 'Order detail'),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const PlaceholderScreen(label: 'Reports'),
      ),
      GoRoute(
        path: '/debug',
        builder: (context, state) => const PlaceholderScreen(label: 'Debug'),
      ),
    ],
  );
}

/// Provider that exposes the app's single [GoRouter].
final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  return createGoRouter();
});
