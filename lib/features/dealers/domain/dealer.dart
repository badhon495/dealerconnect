/// A dealer (a SAP customer master record) as the app uses it.
///
/// Money is integer paisa. [availableCreditPaisa] and [creditUsage] drive the
/// credit bar on the dealer list and detail screens.
class Dealer {
  /// Creates a dealer; [area], [lat] and [lng] are optional because SAP may not
  /// have them.
  const Dealer({
    required this.dealerId,
    required this.name,
    this.area,
    this.lat,
    this.lng,
    required this.creditLimitPaisa,
    required this.outstandingPaisa,
  });

  /// SAP customer number (`KUNNR`), e.g. `0000100023`.
  final String dealerId;

  /// Dealer business name (`NAME1`).
  final String name;

  /// City / area (`ORT01`), when SAP has one.
  final String? area;

  /// Latitude of the shop; null when SAP has no coordinate.
  final double? lat;

  /// Longitude of the shop; null when SAP has no coordinate.
  final double? lng;

  /// Credit limit (`KLIMK`) in paisa.
  final int creditLimitPaisa;

  /// Open receivables (`SKFOR`) in paisa.
  final int outstandingPaisa;

  /// Credit still available; negative once the dealer is over the limit.
  int get availableCreditPaisa => creditLimitPaisa - outstandingPaisa;

  /// Share of the credit limit already used, clamped to `0.0`..`1.0`.
  ///
  /// A zero (or missing) limit is treated as fully used only when something is
  /// outstanding, so the progress bar never divides by zero.
  double get creditUsage {
    if (creditLimitPaisa <= 0) {
      return outstandingPaisa > 0 ? 1.0 : 0.0;
    }
    return (outstandingPaisa / creditLimitPaisa).clamp(0.0, 1.0).toDouble();
  }
}
