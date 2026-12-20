import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/debug/debug_screen.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/dealers/presentation/dealer_detail_screen.dart';
import '../features/dealers/presentation/dealer_list_screen.dart';
import '../features/orders/presentation/new_order_screen.dart';
import '../features/orders/presentation/order_detail_screen.dart';
import '../features/orders/presentation/order_list_screen.dart';
import '../features/reports/presentation/reports_screen.dart';
import 'app_drawer.dart';

/// A temporary placeholder page shown at a route until the real feature
/// screen is implemented.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({
    super.key,
    required this.label,
    this.showDrawer = true,
  });

  /// Short label describing the route; shown in the app bar and body.
  final String label;

  /// Whether to show the main navigation drawer; off for pushed sub-screens.
  final bool showDrawer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(label)),
      drawer: showDrawer ? const AppDrawer() : null,
      body: Center(child: Text('$label — coming soon')),
    );
  }
}

/// Bridges Riverpod's auth state to the [Listenable] go_router wants, so the
/// router can be built once and still re-run its redirect on login/logout.
class RouterRefreshNotifier extends ChangeNotifier {
  /// Asks go_router to re-evaluate the current location's redirect.
  void notify() => notifyListeners();
}

/// Creates the app's [GoRouter].
///
/// [ref] is used by the redirect to read the auth state; [refreshListenable]
/// is notified whenever that state changes.
GoRouter createGoRouter({
  required Ref ref,
  required Listenable refreshListenable,
}) {
  return GoRouter(
    initialLocation: '/dealers',
    refreshListenable: refreshListenable,
    redirect: (context, state) => _authRedirect(ref, state),
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/dealers',
        builder: (context, state) => const DealerListScreen(),
      ),
      GoRoute(
        path: '/dealers/:id',
        builder: (context, state) =>
            DealerDetailScreen(dealerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const OrderListScreen(),
      ),
      GoRoute(
        path: '/orders/new',
        builder: (context, state) => NewOrderScreen(
          dealerId: state.uri.queryParameters['dealerId'],
          fromOrderId: state.uri.queryParameters['from'],
        ),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) =>
            OrderDetailScreen(orderId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/reports',
        builder: (context, state) => const ReportsScreen(),
      ),
      GoRoute(path: '/debug', builder: (context, state) => const DebugScreen()),
    ],
  );
}

/// Sends signed-out reps to `/login` and signed-in reps away from it.
///
/// While the stored session is still being restored, navigation is left alone;
/// the refresh notifier re-runs this once the restore resolves.
String? _authRedirect(Ref ref, GoRouterState state) {
  final auth = ref.read(authControllerProvider);
  if (auth.isLoading && !auth.hasValue) {
    return null;
  }
  final loggedIn = auth.value != null;
  final atLogin = state.matchedLocation == '/login';
  if (!loggedIn) {
    return atLogin ? null : '/login';
  }
  return atLogin ? '/dealers' : null;
}

/// Provider that exposes the app's single [GoRouter].
final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  final refresh = RouterRefreshNotifier();
  ref.onDispose(refresh.dispose);
  // Built once: auth changes nudge the existing router instead of replacing it.
  ref.listen(authControllerProvider, (previous, next) => refresh.notify());
  return createGoRouter(ref: ref, refreshListenable: refresh);
});
