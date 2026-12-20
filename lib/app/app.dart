import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dealerconnect/app/router.dart';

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
      routerConfig: router,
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
