import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dealerconnect/core/notifications/notification_service.dart';
import 'package:dealerconnect/core/sync/sync_engine.dart';
import 'package:dealerconnect/core/sync/sync_triggers.dart';
import 'package:dealerconnect/features/auth/data/auth_repository_impl.dart';
import 'package:dealerconnect/features/auth/domain/auth_repository.dart';
import 'package:dealerconnect/features/auth/domain/auth_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Restores an already signed-in session so the lifecycle starts its work.
class _SignedInAuthRepository implements AuthRepository {
  @override
  Future<AuthSession?> restore() async => AuthSession(
    accessToken: 'access',
    refreshToken: 'refresh',
    expiresAt: DateTime.utc(2027),
  );

  @override
  Future<AuthSession> login(String username, String password) {
    throw UnimplementedError();
  }

  @override
  Future<AuthSession> refresh() {
    throw UnimplementedError();
  }

  @override
  Future<void> logout() async {}
}

/// Records what the lifecycle asks the platform to show.
class _FakeNotificationService implements NotificationService {
  final List<({int synced, int rejected})> results = [];
  int inits = 0;

  @override
  Future<void> init() async {
    inits++;
  }

  @override
  Future<void> showSyncResult({
    required int synced,
    required int rejected,
  }) async {
    results.add((synced: synced, rejected: rejected));
  }
}

void main() {
  /// Pumps [SyncLifecycle] with spies instead of the sync engine and plugins.
  Widget wrap({
    required Stream<ConnectivityResult> connectivity,
    required Future<SyncReport> Function() onSync,
    required Future<void> Function() onRecover,
    Duration period = const Duration(seconds: 5),
    NotificationService? notifications,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_SignedInAuthRepository()),
        if (notifications != null)
          notificationServiceProvider.overrideWithValue(notifications),
      ],
      child: MaterialApp(
        home: SyncLifecycle(
          period: period,
          connectivityStream: connectivity,
          syncNow: onSync,
          recoverOnStartup: onRecover,
          child: const Text('child'),
        ),
      ),
    );
  }

  /// Unmounts the tree so the periodic timer is cancelled before the test ends.
  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('recovers and syncs on start, on the timer, and on resume', (
    WidgetTester tester,
  ) async {
    final calls = <String>[];
    final connectivity = StreamController<ConnectivityResult>.broadcast();
    addTearDown(connectivity.close);

    await tester.pumpWidget(
      wrap(
        connectivity: connectivity.stream,
        onSync: () async {
          calls.add('sync');
          return const SyncReport();
        },
        onRecover: () async {
          calls.add('recover');
        },
      ),
    );
    // One pump resolves the auth restore, the next drains the startup awaits.
    await tester.pump();
    await tester.pump();
    expect(calls, ['recover', 'sync']);

    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['recover', 'sync', 'sync']);

    // Walk down to paused the way the platform does.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    calls.clear();
    await tester.pump(const Duration(seconds: 15));
    expect(calls, isEmpty, reason: 'the timer is cancelled while paused');

    // Resume syncs immediately and restarts the periodic timer.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls, ['sync']);
    await tester.pump(const Duration(seconds: 5));
    expect(calls, ['sync', 'sync']);

    await disposeTree(tester);
  });

  testWidgets('syncs only when connectivity goes from none to connected', (
    WidgetTester tester,
  ) async {
    final calls = <String>[];
    final connectivity = StreamController<ConnectivityResult>.broadcast();
    addTearDown(connectivity.close);

    await tester.pumpWidget(
      wrap(
        connectivity: connectivity.stream,
        onSync: () async {
          calls.add('sync');
          return const SyncReport();
        },
        onRecover: () async {},
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(calls, ['sync']);

    connectivity.add(ConnectivityResult.none);
    await tester.pump();
    connectivity.add(ConnectivityResult.wifi);
    await tester.pump();
    expect(calls, ['sync', 'sync'], reason: 'none -> wifi is a regained hint');

    connectivity.add(ConnectivityResult.wifi);
    await tester.pump();
    expect(calls, [
      'sync',
      'sync',
    ], reason: 'staying connected changes nothing');

    connectivity.add(ConnectivityResult.none);
    await tester.pump();
    connectivity.add(ConnectivityResult.mobile);
    await tester.pump();
    expect(calls, ['sync', 'sync', 'sync']);

    await disposeTree(tester);
  });

  testWidgets('a throwing sync is logged, not thrown into the tree', (
    WidgetTester tester,
  ) async {
    final connectivity = StreamController<ConnectivityResult>.broadcast();
    addTearDown(connectivity.close);

    await tester.pumpWidget(
      wrap(
        connectivity: connectivity.stream,
        onSync: () async => throw StateError('boom'),
        onRecover: () async {},
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('child'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await disposeTree(tester);
  });

  testWidgets('notifies after a background sync that pushed or rejected work', (
    WidgetTester tester,
  ) async {
    final notifications = _FakeNotificationService();
    final connectivity = StreamController<ConnectivityResult>.broadcast();
    addTearDown(connectivity.close);

    await tester.pumpWidget(
      wrap(
        connectivity: connectivity.stream,
        notifications: notifications,
        onSync: () async => const SyncReport(pushed: 2, rejected: 1),
        onRecover: () async {},
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(notifications.inits, 1);
    expect(notifications.results, [(synced: 2, rejected: 1)]);

    await disposeTree(tester);
  });

  testWidgets('stays silent when a background sync changed nothing', (
    WidgetTester tester,
  ) async {
    final notifications = _FakeNotificationService();
    final connectivity = StreamController<ConnectivityResult>.broadcast();
    addTearDown(connectivity.close);

    await tester.pumpWidget(
      wrap(
        connectivity: connectivity.stream,
        notifications: notifications,
        onSync: () async => const SyncReport(),
        onRecover: () async {},
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(notifications.inits, 1);
    expect(notifications.results, isEmpty);

    await disposeTree(tester);
  });
}
