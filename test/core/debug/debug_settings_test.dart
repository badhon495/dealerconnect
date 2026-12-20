import 'dart:convert';

import 'package:dealerconnect/core/db/app_database.dart';
import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/erp/api_exception.dart';
import 'package:dealerconnect/core/erp/fake_erp_api.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps the event loop until [condition] holds, so async DB reads settle
/// without a fixed sleep.
Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 100 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('DebugSettings serialization', () {
    test('toJson/fromJson round-trip keeps every field', () {
      const settings = DebugSettings(
        networkOnline: false,
        failureRate: 0.25,
        minLatencyMs: 100,
        maxLatencyMs: 400,
        timeoutAfterCommit: true,
        mockLocation: (lat: 23.8759, lng: 90.3795),
      );

      final restored = DebugSettings.fromJson(settings.toJson());

      expect(restored.networkOnline, isFalse);
      expect(restored.failureRate, 0.25);
      expect(restored.minLatencyMs, 100);
      expect(restored.maxLatencyMs, 400);
      expect(restored.timeoutAfterCommit, isTrue);
      expect(restored.mockLocation, (lat: 23.8759, lng: 90.3795));
    });

    test('fromJson falls back to defaults for missing keys', () {
      final restored = DebugSettings.fromJson(<String, Object?>{});

      expect(restored.networkOnline, isTrue);
      expect(restored.failureRate, 0);
      expect(restored.minLatencyMs, 300);
      expect(restored.maxLatencyMs, 1200);
      expect(restored.timeoutAfterCommit, isFalse);
      expect(restored.mockLocation, isNull);
    });

    test('fromJson tolerates string and out-of-range values', () {
      final restored = DebugSettings.fromJson(<String, Object?>{
        'networkOnline': 'false',
        'failureRate': '1.5',
        'minLatencyMs': '250',
        'maxLatencyMs': 40,
        'timeoutAfterCommit': 'yes',
        'mockLocation': <String, Object?>{'lat': '23.8', 'lng': 90.4},
      });

      expect(restored.networkOnline, isFalse);
      expect(restored.failureRate, 1);
      expect(restored.minLatencyMs, 250);
      expect(restored.maxLatencyMs, 250);
      expect(restored.timeoutAfterCommit, isFalse);
      expect(restored.mockLocation, (lat: 23.8, lng: 90.4));
    });

    test('fromJson ignores a malformed mock location', () {
      final restored = DebugSettings.fromJson(<String, Object?>{
        'mockLocation': <String, Object?>{'lat': 'north'},
      });

      expect(restored.mockLocation, isNull);
    });

    test('tryDecode returns null for absent or corrupt data', () {
      expect(DebugSettings.tryDecode(null), isNull);
      expect(DebugSettings.tryDecode('   '), isNull);
      expect(DebugSettings.tryDecode('not json'), isNull);
      expect(DebugSettings.tryDecode('[]'), isNull);
    });

    test('tryDecode reads back a stored JSON string', () {
      const settings = DebugSettings(networkOnline: false, failureRate: 0.5);
      final stored = jsonEncode(settings.toJson());

      final restored = DebugSettings.tryDecode(stored);

      expect(restored, isNotNull);
      expect(restored!.networkOnline, isFalse);
      expect(restored.failureRate, 0.5);
    });
  });

  group('DebugSettings.copyWith', () {
    test('replaces only the requested fields', () {
      const base = DebugSettings(mockLocation: (lat: 1, lng: 2));

      final changed = base.copyWith(failureRate: 0.75);

      expect(changed.failureRate, 0.75);
      expect(changed.networkOnline, base.networkOnline);
      expect(changed.mockLocation, base.mockLocation);
    });

    test('clears the mock location only when asked explicitly', () {
      const base = DebugSettings(mockLocation: (lat: 1, lng: 2));

      expect(base.copyWith().mockLocation, (lat: 1, lng: 2));
      expect(base.copyWith(mockLocation: null).mockLocation, (lat: 1, lng: 2));
      expect(base.copyWith(clearMockLocation: true).mockLocation, isNull);
    });
  });

  group('DebugSettingsNotifier persistence', () {
    test(
      'saves every change to sync_meta and restores it on restart',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(debugSettingsProvider.notifier);
        await notifier.setNetworkOnline(false);
        await notifier.setFailureRate(0.4);
        await notifier.setLatency(minMs: 50, maxMs: 80);
        await notifier.setMockLocation((lat: 23.8759, lng: 90.3795));

        final stored = await db.syncMetaDao.readValue(DebugSettings.storageKey);
        final decoded = DebugSettings.tryDecode(stored);
        expect(decoded, isNotNull);
        expect(decoded!.networkOnline, isFalse);
        expect(decoded.failureRate, 0.4);
        expect(decoded.minLatencyMs, 50);
        expect(decoded.mockLocation, (lat: 23.8759, lng: 90.3795));

        // A fresh container simulates the next app launch.
        final restarted = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(restarted.dispose);
        restarted.read(debugSettingsProvider);
        await _waitFor(
          () => !restarted.read(debugSettingsProvider).networkOnline,
        );

        final restored = restarted.read(debugSettingsProvider);
        expect(restored.networkOnline, isFalse);
        expect(restored.failureRate, 0.4);
        expect(restored.maxLatencyMs, 80);
      },
    );

    test(
      'the app ERP honours a saved offline switch on its first call',
      () async {
        final db = AppDatabase.forTesting(NativeDatabase.memory());
        addTearDown(db.close);
        await db.syncMetaDao.writeValue(
          DebugSettings.storageKey,
          jsonEncode(const DebugSettings(networkOnline: false).toJson()),
        );

        // Fresh launch: the very first ERP call races the settings restore.
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        await expectLater(
          container.read(erpApiProvider).fetchDealers(),
          throwsA(isA<NetworkException>()),
        );
      },
    );

    test('reset clears the mock location and restores defaults', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(debugSettingsProvider.notifier);
      await notifier.setNetworkOnline(false);
      await notifier.setMockLocation((lat: 1, lng: 2));
      await notifier.reset();

      final current = container.read(debugSettingsProvider);
      expect(current.networkOnline, isTrue);
      expect(current.mockLocation, isNull);
      expect(current.failureRate, 0);

      final stored = await db.syncMetaDao.readValue(DebugSettings.storageKey);
      expect(DebugSettings.tryDecode(stored)?.networkOnline, isTrue);
    });
  });
}
