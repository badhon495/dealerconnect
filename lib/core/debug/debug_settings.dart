import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/app_database.dart';
import '../utils/logger.dart';

/// Immutable knobs for the demo/debug panel.
///
/// The fake ERP reads them on every call, so flipping a switch changes the
/// next request without rebuilding anything.
class DebugSettings {
  /// Creates a settings snapshot; defaults describe a healthy network.
  const DebugSettings({
    this.networkOnline = true,
    this.failureRate = 0,
    this.minLatencyMs = 300,
    this.maxLatencyMs = 1200,
    this.timeoutAfterCommit = false,
    this.mockLocation,
  });

  /// Key under which the settings JSON is stored in the `sync_meta` table.
  static const String storageKey = 'debug_settings';

  /// When false the fake ERP throws a network error for every call.
  final bool networkOnline;

  /// Probability (0..1) that a call fails with a 5xx server error.
  final double failureRate;

  /// Lower bound of the simulated latency, in milliseconds.
  final int minLatencyMs;

  /// Upper bound of the simulated latency, in milliseconds.
  final int maxLatencyMs;

  /// When true, a committed order throws a timeout afterwards; proves
  /// idempotency because retrying must not create a second order.
  final bool timeoutAfterCommit;

  /// Overrides the device GPS so the geofenced check-in can be demonstrated
  /// anywhere; `null` means "use the real location".
  final ({double lat, double lng})? mockLocation;

  /// Returns a copy with the given fields replaced.
  ///
  /// [clearMockLocation] exists because passing `null` for [mockLocation]
  /// cannot distinguish "leave unchanged" from "clear".
  DebugSettings copyWith({
    bool? networkOnline,
    double? failureRate,
    int? minLatencyMs,
    int? maxLatencyMs,
    bool? timeoutAfterCommit,
    ({double lat, double lng})? mockLocation,
    bool clearMockLocation = false,
  }) {
    return DebugSettings(
      networkOnline: networkOnline ?? this.networkOnline,
      failureRate: failureRate ?? this.failureRate,
      minLatencyMs: minLatencyMs ?? this.minLatencyMs,
      maxLatencyMs: maxLatencyMs ?? this.maxLatencyMs,
      timeoutAfterCommit: timeoutAfterCommit ?? this.timeoutAfterCommit,
      mockLocation: clearMockLocation
          ? null
          : (mockLocation ?? this.mockLocation),
    );
  }

  /// Serializes the settings for the `sync_meta` key/value table.
  Map<String, Object?> toJson() {
    final location = mockLocation;
    return <String, Object?>{
      'networkOnline': networkOnline,
      'failureRate': failureRate,
      'minLatencyMs': minLatencyMs,
      'maxLatencyMs': maxLatencyMs,
      'timeoutAfterCommit': timeoutAfterCommit,
      'mockLocation': location == null
          ? null
          : <String, Object?>{'lat': location.lat, 'lng': location.lng},
    };
  }

  /// Rebuilds settings from JSON, falling back to defaults for keys that are
  /// missing, mistyped or out of range so a stale row can never block startup.
  factory DebugSettings.fromJson(Map<String, Object?> json) {
    const defaults = DebugSettings();
    final minLatency = _asInt(json['minLatencyMs']) ?? defaults.minLatencyMs;
    final rawMaxLatency = _asInt(json['maxLatencyMs']) ?? defaults.maxLatencyMs;
    final failureRate = (_asDouble(json['failureRate']) ?? defaults.failureRate)
        .clamp(0.0, 1.0)
        .toDouble();

    return DebugSettings(
      networkOnline: _asBool(json['networkOnline']) ?? defaults.networkOnline,
      failureRate: failureRate,
      minLatencyMs: minLatency < 0 ? 0 : minLatency,
      maxLatencyMs: rawMaxLatency < minLatency ? minLatency : rawMaxLatency,
      timeoutAfterCommit:
          _asBool(json['timeoutAfterCommit']) ?? defaults.timeoutAfterCommit,
      mockLocation: _parseLocation(json['mockLocation']),
    );
  }

  /// Decodes a stored JSON string; `null` when it is absent or unreadable.
  static DebugSettings? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        return null;
      }
      final map = <String, Object?>{};
      for (final entry in decoded.entries) {
        final key = entry.key;
        if (key is String) {
          map[key] = entry.value;
        }
      }
      return DebugSettings.fromJson(map);
    } on FormatException {
      return null;
    }
  }
}

/// Holds [DebugSettings] and persists every change to the `sync_meta` table.
///
/// Writes are chained so rapid slider changes cannot land out of order.
class DebugSettingsNotifier extends Notifier<DebugSettings> {
  Future<void> _writeQueue = Future<void>.value();
  bool _disposed = false;
  bool _changed = false;

  late Future<void> _ready;

  /// Completes once the persisted settings were applied (or found missing).
  ///
  /// The fake ERP awaits it so a sync at app start honours a saved
  /// "ERP unreachable" instead of the defaults.
  Future<void> get ready => _ready;

  @override
  DebugSettings build() {
    ref.onDispose(() => _disposed = true);
    _ready = Future<void>.microtask(_restore).catchError((Object error) {
      log('Failed to restore debug settings: $error');
    });
    return const DebugSettings();
  }

  /// Turns the simulated network on or off.
  Future<void> setNetworkOnline(bool value) {
    return _persist(state.copyWith(networkOnline: value));
  }

  /// Sets the probability (0..1) of a simulated 5xx failure.
  Future<void> setFailureRate(double value) {
    return _persist(
      state.copyWith(failureRate: value.clamp(0.0, 1.0).toDouble()),
    );
  }

  /// Sets the simulated latency window in milliseconds.
  Future<void> setLatency({required int minMs, required int maxMs}) {
    final min = minMs < 0 ? 0 : minMs;
    return _persist(
      state.copyWith(
        minLatencyMs: min,
        maxLatencyMs: maxMs < min ? min : maxMs,
      ),
    );
  }

  /// Toggles the "commit, then time out" demo mode.
  Future<void> setTimeoutAfterCommit(bool value) {
    return _persist(state.copyWith(timeoutAfterCommit: value));
  }

  /// Sets the mock GPS fix, or clears it when [value] is `null`.
  Future<void> setMockLocation(({double lat, double lng})? value) {
    return _persist(
      state.copyWith(mockLocation: value, clearMockLocation: value == null),
    );
  }

  /// Restores the default settings and persists them.
  Future<void> reset() => _persist(const DebugSettings());

  Future<void> _restore() async {
    final db = ref.read(appDatabaseProvider);
    final raw = await db.syncMetaDao.readValue(DebugSettings.storageKey);
    // Never overwrite a change the user made while the read was in flight.
    if (_disposed || _changed) {
      return;
    }
    final restored = DebugSettings.tryDecode(raw);
    if (restored != null) {
      state = restored;
    }
  }

  Future<void> _persist(DebugSettings next) {
    _changed = true;
    state = next;
    final payload = jsonEncode(next.toJson());
    final db = ref.read(appDatabaseProvider);
    _writeQueue = _writeQueue.then((_) async {
      try {
        await db.syncMetaDao.writeValue(DebugSettings.storageKey, payload);
      } on Exception catch (error) {
        log('Failed to persist debug settings: $error');
      }
    });
    return _writeQueue;
  }
}

/// Debug panel settings; the fake ERP reads this on every call.
final debugSettingsProvider =
    NotifierProvider<DebugSettingsNotifier, DebugSettings>(
      DebugSettingsNotifier.new,
    );

bool? _asBool(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is String) {
    final normalised = value.trim().toLowerCase();
    if (normalised == 'true') {
      return true;
    }
    if (normalised == 'false') {
      return false;
    }
  }
  return null;
}

int? _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.round();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

double? _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value.trim());
  }
  return null;
}

({double lat, double lng})? _parseLocation(Object? value) {
  if (value is! Map) {
    return null;
  }
  final lat = _asDouble(value['lat']);
  final lng = _asDouble(value['lng']);
  if (lat == null || lng == null) {
    return null;
  }
  return (lat: lat, lng: lng);
}
