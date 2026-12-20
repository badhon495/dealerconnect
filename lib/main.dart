import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const DealerConnectApp());
}

/// Root application widget. Replaced with full app shell in Phase 0.5.
class DealerConnectApp extends StatelessWidget {
  const DealerConnectApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DealerConnect',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
      ),
      home: const Scaffold(
        body: Center(child: Text('DealerConnect')),
      ),
    );
  }
}
