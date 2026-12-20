import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_messenger.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../notifications/notification_service.dart';
import '../utils/logger.dart';
import 'sync_engine.dart';

/// Collapses connectivity_plus' list of active transports into one result.
///
/// Any real transport wins over [ConnectivityResult.none]; an empty list is
/// treated as offline.
ConnectivityResult normalizeConnectivity(List<ConnectivityResult> results) {
  for (final result in results) {
    if (result != ConnectivityResult.none) {
      return result;
    }
  }
  return ConnectivityResult.none;
}

/// Keeps the outbox moving while the app is running.
///
/// When a session appears it recovers crash-stuck entries and syncs once, then
/// syncs on every resume, every [period] while the app stays resumed, and when
/// connectivity comes back from none. Connectivity is only a hint: the sync
/// engine always attempts the request and classifies the real outcome.
///
/// [period], [connectivityStream], [syncNow] and [recoverOnStartup] are
/// injectable so widget tests can drive the lifecycle without the plugins.
class SyncLifecycle extends ConsumerStatefulWidget {
  /// Wraps [child] with the sync triggers.
  const SyncLifecycle({
    super.key,
    required this.child,
    this.period = const Duration(seconds: 60),
    this.connectivityStream,
    this.syncNow,
    this.recoverOnStartup,
  });

  /// The part of the app below the triggers, normally the router's child.
  final Widget child;

  /// How often the foreground timer retries the outbox.
  final Duration period;

  /// Connectivity events; defaults to the connectivity_plus stream.
  final Stream<ConnectivityResult>? connectivityStream;

  /// Sync entry point; defaults to the app's [SyncEngine].
  final Future<SyncReport> Function()? syncNow;

  /// Startup recovery; defaults to the app's [SyncEngine].
  final Future<void> Function()? recoverOnStartup;

  @override
  ConsumerState<SyncLifecycle> createState() => _SyncLifecycleState();
}

class _SyncLifecycleState extends ConsumerState<SyncLifecycle> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<ConnectivityResult>? _connectivity;
  Timer? _timer;
  bool _signedIn = false;
  bool _resumed = true;
  bool _connected = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: _onResumed,
      onPause: _onPaused,
      onHide: _onPaused,
      onDetach: _onPaused,
    );
    final stream =
        widget.connectivityStream ??
        Connectivity().onConnectivityChanged.map(normalizeConnectivity);
    _connectivity = stream.listen(
      _onConnectivity,
      onError: (Object error) => log('Connectivity stream failed: $error'),
    );
    unawaited(_initNotifications());
    _setSignedIn(ref.read(authControllerProvider).value != null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _connectivity?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      _setSignedIn(next.value != null);
    });
    return widget.child;
  }

  /// Starts or stops the foreground triggers as the session appears or ends.
  void _setSignedIn(bool signedIn) {
    if (_signedIn == signedIn) {
      return;
    }
    _signedIn = signedIn;
    _startTimer();
    if (signedIn) {
      unawaited(_startup());
    }
  }

  Future<void> _startup() async {
    try {
      await _recover();
    } catch (error, stackTrace) {
      log('Sync recovery failed: $error\n$stackTrace');
    }
    await _sync();
  }

  Future<void> _recover() {
    final injected = widget.recoverOnStartup;
    if (injected != null) {
      return injected();
    }
    return ref.read(syncEngineProvider).recoverOnStartup();
  }

  /// Runs one sync; a failure is logged, never thrown into the widget tree.
  Future<void> _sync() async {
    try {
      final report = await _runSync();
      if (report.error != null) {
        log('Sync finished with an error: ${report.error}');
      }
      await _notify(report);
    } catch (error, stackTrace) {
      log('Sync failed: $error\n$stackTrace');
    }
  }

  /// Reports a background sync that actually changed something.
  ///
  /// Android gets a local notification; web shows the same summary as an
  /// in-app SnackBar through [appScaffoldMessengerKey]. A quiet run (nothing
  /// pushed, nothing rejected) stays silent, and notification failures are
  /// logged so they never break the sync itself.
  Future<void> _notify(SyncReport report) async {
    if (report.pushed == 0 && report.rejected == 0) {
      return;
    }
    if (kIsWeb) {
      final parts = <String>[
        if (report.pushed > 0) '${report.pushed} synced',
        if (report.rejected > 0) '${report.rejected} rejected',
      ];
      appScaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Sync finished · ${parts.join(' · ')}')),
      );
      return;
    }
    try {
      await ref
          .read(notificationServiceProvider)
          .showSyncResult(synced: report.pushed, rejected: report.rejected);
    } catch (error, stackTrace) {
      log('Sync notification failed: $error\n$stackTrace');
    }
  }

  /// Prepares the platform notification channel once, ignoring failures.
  Future<void> _initNotifications() async {
    try {
      await ref.read(notificationServiceProvider).init();
    } catch (error, stackTrace) {
      log('Notification setup failed: $error\n$stackTrace');
    }
  }

  Future<SyncReport> _runSync() {
    final injected = widget.syncNow;
    if (injected != null) {
      return injected();
    }
    return ref.read(syncEngineProvider).syncNow();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_signedIn || !_resumed) {
      return;
    }
    _timer = Timer.periodic(widget.period, (_) => _sync());
  }

  void _onPaused() {
    _resumed = false;
    _timer?.cancel();
    _timer = null;
  }

  void _onResumed() {
    _resumed = true;
    _startTimer();
    if (_signedIn) {
      unawaited(_sync());
    }
  }

  void _onConnectivity(ConnectivityResult result) {
    final connected = result != ConnectivityResult.none;
    final regained = connected && !_connected;
    _connected = connected;
    if (regained && _signedIn) {
      unawaited(_sync());
    }
  }
}
