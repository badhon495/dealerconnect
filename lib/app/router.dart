import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/login_screen.dart';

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
