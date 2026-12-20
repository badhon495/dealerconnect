import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tells the rep about work the background sync finished without them.
///
/// Kept behind an interface so the widget tests and the web build never touch
/// the platform plugin, and so a future push/FCM implementation can slot in.
abstract class NotificationService {
  /// Prepares the platform channel and, on Android 13+, asks for permission.
  ///
  /// Safe to call more than once; implementations should make it idempotent.
  Future<void> init();

  /// Shows the outcome of one background sync.
  ///
  /// Called only when something actually changed ([synced] or [rejected] is
  /// positive), so a quiet poll never buzzes the rep.
  Future<void> showSyncResult({required int synced, required int rejected});
}

/// [NotificationService] for Android, backed by local notifications.
///
/// Web and desktop have no local-notification plugin in this app: the web demo
/// shows an in-app SnackBar instead (see `SyncLifecycle`), so they get
/// [NoopNotificationService].
class LocalNotificationService implements NotificationService {
  /// Creates the service; [plugin] is injectable so tests can fake the channel.
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// One id for every sync result: a newer notification replaces the older one
  /// instead of stacking up a queue of stale summaries.
  static const int _syncNotificationId = 1;

  /// The single channel the app posts to; users can mute it in Android
  /// settings without touching anything else.
  static const AndroidNotificationDetails _syncDetails =
      AndroidNotificationDetails(
        'sync',
        'Sync updates',
        channelDescription:
            'Order sync results while the app is in the background',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

  bool _initialized = false;

  @override
  Future<void> init() async {
    if (_initialized) {
      return;
    }
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(settings: settings);
    // Android 13+ requires a runtime permission; older versions return null
    // from the platform-specific lookup and need nothing.
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    _initialized = true;
  }

  @override
  Future<void> showSyncResult({
    required int synced,
    required int rejected,
  }) async {
    if (!_initialized) {
      await init();
    }
    final parts = <String>[
      if (synced > 0) '$synced order${synced == 1 ? '' : 's'} synced',
      if (rejected > 0) '$rejected rejected',
    ];
    if (parts.isEmpty) {
      return;
    }
    await _plugin.show(
      id: _syncNotificationId,
      title: 'Sync finished',
      body: parts.join(' · '),
      notificationDetails: const NotificationDetails(android: _syncDetails),
    );
  }
}

/// [NotificationService] that does nothing, for web and desktop.
class NoopNotificationService implements NotificationService {
  /// Creates the no-op service.
  const NoopNotificationService();

  @override
  Future<void> init() async {}

  @override
  Future<void> showSyncResult({
    required int synced,
    required int rejected,
  }) async {}
}

/// The platform-appropriate notification service: local notifications on
/// Android, no-op everywhere else (web uses the in-app SnackBar).
final notificationServiceProvider = Provider<NotificationService>((ref) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return const NoopNotificationService();
  }
  return LocalNotificationService();
});
