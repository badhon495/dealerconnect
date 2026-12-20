import 'dart:math';

import 'package:dealerconnect/core/sync/backoff.dart';
import 'package:flutter_test/flutter_test.dart';

/// A [Random] that always returns the lowest or highest value, making jitter
/// deterministic so exact backoff bounds can be asserted.
class _ExtremeRandom implements Random {
  const _ExtremeRandom({required this.highest});

  final bool highest;

  @override
  bool nextBool() => highest;

  @override
  double nextDouble() => highest ? 1 : 0;

  @override
  int nextInt(int max) => highest ? max - 1 : 0;
}

int _ms(Duration duration) => duration.inMilliseconds;

void main() {
  group('backoffDelay', () {
    test('grows exponentially and caps at 5 minutes (upper bound)', () {
      const upper = _ExtremeRandom(highest: true);
      expect(
        [
          for (var attempts = 1; attempts <= 8; attempts++)
            backoffDelay(attempts, random: upper),
        ].map(_ms),
        [5000, 10000, 20000, 40000, 80000, 160000, 300000, 300000],
      );
    });

    test('jitter keeps at least half the computed delay (lower bound)', () {
      const lower = _ExtremeRandom(highest: false);
      expect(
        [
          for (var attempts = 1; attempts <= 8; attempts++)
            backoffDelay(attempts, random: lower),
        ].map(_ms),
        [2500, 5000, 10000, 20000, 40000, 80000, 150000, 150000],
      );
    });

    test('attempts below 1 behave like the first attempt', () {
      const upper = _ExtremeRandom(highest: true);
      expect(_ms(backoffDelay(0, random: upper)), 5000);
      expect(_ms(backoffDelay(-5, random: upper)), 5000);
    });

    test('random jitter stays within [50%, 100%] of the capped delay', () {
      final random = Random(42);
      final seen = <int>{};
      for (var attempts = 1; attempts <= 10; attempts++) {
        final rawMs = min(5000 << (attempts - 1), 300000);
        final lower = rawMs ~/ 2;
        for (var i = 0; i < 50; i++) {
          final delay = _ms(backoffDelay(attempts, random: random));
          expect(delay, inInclusiveRange(lower, rawMs));
          seen.add(delay);
        }
      }
      expect(seen.length, greaterThan(50), reason: 'jitter should vary');
    });

    test('extreme attempt counts never overflow or exceed the cap', () {
      final delay = backoffDelay(1000000, random: Random(1));
      expect(delay.inMilliseconds, inInclusiveRange(150000, 300000));
    });
  });
}
