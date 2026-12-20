import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dealerconnect/app/app_messenger.dart';
import 'package:dealerconnect/app/router.dart';
import 'package:dealerconnect/core/sync/sync_triggers.dart';

/// Root application widget.
///
/// It watches the provider-defined [GoRouter] and hands it to
/// [MaterialApp.router], so the router can be overridden in tests.
class App extends ConsumerWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    return MaterialApp.router(
      title: 'DealerConnect',
      theme: _buildTheme(),
      // Used by the sync lifecycle for web SnackBars; it sits above every
      // route so a background sync can report from any screen.
      scaffoldMessengerKey: appScaffoldMessengerKey,
      routerConfig: router,
      // The triggers sit above every routed screen so they run once, not per
      // page, and keep the 60 s timer in step with the app lifecycle.
      builder: (context, child) =>
          SyncLifecycle(child: child ?? const SizedBox.shrink()),
    );
  }
}

/// Builds the app theme: Material 3 with a neutral blue-grey seed color.
ThemeData _buildTheme() {
  return ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
  );
}
