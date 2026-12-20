import 'dart:math';

/// Base delay before the first retry of a failed outbox entry.
const int _baseDelayMs = 5000;

/// Maximum delay between retries (5 minutes).
const int _maxDelayMs = 5 * 60 * 1000;

/// Computes the delay before retrying a failed outbox push.
///
/// [attempts] is the attempt count after the failure (1 => ~5 s). The raw
/// delay is `5 s * 2^(attempts - 1)`, capped at 5 minutes. Jitter keeps the
/// result in `[50%, 100%]` of that value ("half jitter"): retries spread out
/// instead of thundering herd, while still waiting at least half the computed
/// backoff.
Duration backoffDelay(int attempts, {Random? random}) {
  final count = attempts < 1 ? 1 : attempts;
  final exponent = count - 1;
  final rawMs = exponent >= 6
      ? _maxDelayMs
      : min(_maxDelayMs, _baseDelayMs << exponent);
  final minMs = rawMs ~/ 2;
  final rng = random ?? Random();
  final jitteredMs = minMs + rng.nextInt(rawMs - minMs + 1);
  return Duration(milliseconds: jitteredMs);
}
