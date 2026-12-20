/// Where a recorded payment stands in the offline sync lifecycle.
///
/// The stored name in `payments.status` is the enum name, so [byName] is the
/// only conversion needed between the database and the UI.
enum PaymentStatus {
  /// Stored locally, not pushed to the ERP yet.
  pending,

  /// Currently being pushed by the sync engine.
  syncing,

  /// Accepted by the ERP.
  synced,

  /// Last push failed with a retryable error; the outbox will try again.
  retrying,

  /// ERP rejected the payment for a business reason; never retried.
  rejected;

  /// Parses a stored status name, falling back to [pending] for unknown values.
  static PaymentStatus byName(String? name) {
    for (final status in values) {
      if (status.name == name) {
        return status;
      }
    }
    return pending;
  }
}

/// A dealer payment taken on the device, local until the ERP accepts it.
class Payment {
  /// Creates a payment; [id] is generated on the device and doubles as the ERP
  /// idempotency key (the "merchant invoice number"), so it must never change.
  const Payment({
    required this.id,
    required this.dealerId,
    required this.amountPaisa,
    required this.method,
    this.reference,
    required this.status,
    required this.createdAt,
  });

  /// Device-generated uuid v4; the idempotency key sent to the ERP.
  final String id;

  /// SAP customer number (`KUNNR`) of the dealer paid.
  final String dealerId;

  /// Amount collected, in integer paisa.
  final int amountPaisa;

  /// How the money was taken, e.g. `mobile_wallet` or `cash`.
  final String method;

  /// Wallet/bank transaction reference, when the gateway returned one.
  final String? reference;

  /// Current sync state.
  final PaymentStatus status;

  /// When the rep recorded the payment.
  final DateTime createdAt;
}
