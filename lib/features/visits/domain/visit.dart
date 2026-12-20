/// Where a check-in stands in the offline sync lifecycle.
///
/// The stored name in `visits.status` is the enum name, so [byName] is the only
/// conversion needed between the database and the UI.
enum VisitStatus {
  /// Stored locally, not pushed to the ERP yet.
  pending,

  /// Currently being pushed by the sync engine.
  syncing,

  /// Accepted by the ERP.
  synced,

  /// Last push failed with a retryable error; the outbox will try again.
  retrying,

  /// ERP rejected the visit for a business reason; never retried automatically.
  rejected;

  /// Parses a stored status name, falling back to [pending] for unknown values.
  static VisitStatus byName(String? name) {
    for (final status in values) {
      if (status.name == name) {
        return status;
      }
    }
    return pending;
  }
}

/// A dealer check-in recorded by a rep, local until the sync engine pushes it.
class Visit {
  /// Creates a visit; [id] is generated on the device and doubles as the ERP
  /// idempotency key, so it must never change.
  const Visit({
    required this.id,
    required this.dealerId,
    this.lat,
    this.lng,
    this.accuracyM,
    this.distanceM,
    required this.checkedInAt,
    required this.status,
  });

  /// Device-generated uuid v4; the idempotency key sent to the ERP.
  final String id;

  /// SAP customer number (`KUNNR`) of the dealer visited.
  final String dealerId;

  /// Latitude where the rep checked in.
  final double? lat;

  /// Longitude where the rep checked in.
  final double? lng;

  /// GPS accuracy of the check-in, in metres.
  final double? accuracyM;

  /// Distance from the dealer at check-in, in metres.
  final double? distanceM;

  /// When the rep checked in.
  final DateTime checkedInAt;

  /// Current sync state.
  final VisitStatus status;
}
