import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/debug/debug_screen.dart';
import '../core/widgets/state_views.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/dealers/presentation/dealer_list_screen.dart';
import '../features/orders/presentation/new_order_screen.dart';
import '../features/orders/presentation/order_detail_screen.dart';
import '../features/orders/presentation/order_list_screen.dart';
import '../features/reports/presentation/reports_screen.dart';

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
    errorBuilder: (context, state) => const _PageNotFoundScreen(),
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/dealers',
        builder: (context, state) => const DealerListScreen(),
      ),
      GoRoute(
        path: '/dealers/:id',
        builder: (context, state) =>
            DealerDetailRoute(dealerId: state.pathParameters['id']!),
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
    if (atLogin) {
      return null;
    }
    // Web keeps the session in memory only, so a refresh signs the rep out;
    // remember the page to bring them back to it after login.
    return state.matchedLocation == '/dealers'
        ? '/login'
        : Uri(
            path: '/login',
            queryParameters: {'from': state.uri.toString()},
          ).toString();
  }
  if (!atLogin) {
    return null;
  }
  final from = state.uri.queryParameters['from'];
  // Only in-app paths: `from` comes from the address bar.
  return from != null && from.startsWith('/') && !from.startsWith('/login')
      ? from
      : '/dealers';
}

/// Shown for an unknown URL instead of go_router's raw exception text.
class _PageNotFoundScreen extends StatelessWidget {
  const _PageNotFoundScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyView(
              message: 'This page does not exist.',
              icon: Icons.search_off,
            ),
            FilledButton(
              onPressed: () => context.go('/dealers'),
              child: const Text('Go to dealers'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Provider that exposes the app's single [GoRouter].
final Provider<GoRouter> goRouterProvider = Provider<GoRouter>((ref) {
  final refresh = RouterRefreshNotifier();
  ref.onDispose(refresh.dispose);
  // Pushed pages update the address bar too; otherwise a web refresh reopens
  // the page underneath (after a resubmit, the rejected order).
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // Built once: auth changes nudge the existing router instead of replacing it.
  ref.listen(authControllerProvider, (previous, next) => refresh.notify());
  return createGoRouter(ref: ref, refreshListenable: refresh);
});
