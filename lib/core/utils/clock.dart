import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Abstraction over "now" so time-dependent logic (sync backoff, timestamps)
/// can be driven by a fake clock in tests instead of real waiting.
abstract class Clock {
  /// Returns the current instant in UTC.
  DateTime now();
}

/// [Clock] backed by the device clock.
class SystemClock implements Clock {
  /// Creates a clock that reads [DateTime.now].
  const SystemClock();

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// App-wide clock; tests override it with a controllable fake.
final clockProvider = Provider<Clock>((ref) => const SystemClock());
