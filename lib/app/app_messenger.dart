import 'package:material_ui/material_ui.dart';

/// App-wide messenger key, set on `MaterialApp.router`.
///
/// The sync lifecycle runs above every routed screen, so it has no
/// `BuildContext` of its own; on web it uses this key to show the in-app
/// SnackBar that replaces the Android local notification.
final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
