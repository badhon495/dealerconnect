/// First eight characters of an order id, enough to tell orders apart in the
/// UI (ids are uuids and too long to show whole).
String shortOrderId(String id) => id.length <= 8 ? id : id.substring(0, 8);

/// Where an order stands in the offline sync lifecycle.
///
/// The stored name in `orders.status` is the enum name, so [byName] is the only
/// conversion needed between the database and the UI.
enum OrderStatus {
  /// Written locally, not pushed to the ERP yet.
  pending,

  /// Currently being pushed by the sync engine.
  syncing,

  /// Accepted by the ERP; [Order.erpOrderNumber] is set.
  synced,

  /// Last push failed with a retryable error; the outbox will try again.
  retrying,

  /// ERP rejected the order for a business reason; never retried automatically.
  rejected;

  /// Parses a stored status name, falling back to [pending] for unknown values.
  static OrderStatus byName(String? name) {
    for (final status in values) {
      if (status.name == name) {
        return status;
      }
    }
    return pending;
  }
}

/// One product line of an [Order].
class OrderLine {
  /// Creates an order line; the totals are stored so history is immutable even
  /// if the product's price later changes.
  const OrderLine({
    required this.sku,
    required this.productName,
    required this.quantity,
    required this.unitPricePaisa,
    required this.lineTotalPaisa,
  });

  /// Material number (`MATNR`).
  final String sku;

  /// Material description at the time of ordering.
  final String productName;

  /// Number of units ordered (whole packs).
  final int quantity;

  /// Price per unit in paisa at the time of ordering.
  final int unitPricePaisa;

  /// [quantity] x [unitPricePaisa] in paisa.
  final int lineTotalPaisa;
}

/// A sales order taken by a rep, local until the sync engine pushes it.
class Order {
  /// Creates an order; [clientOrderId] is generated on the device and doubles
  /// as the ERP idempotency key, so it must never change.
  const Order({
    required this.clientOrderId,
    required this.dealerId,
    required this.status,
    required this.lines,
    required this.totalPaisa,
    this.erpOrderNumber,
    this.rejectionReason,
    this.replacesOrderId,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Device-generated uuid v4; the idempotency key sent to the ERP.
  final String clientOrderId;

  /// SAP customer number (`KUNNR`) the order belongs to.
  final String dealerId;

  /// Current sync state.
  final OrderStatus status;

  /// Ordered products.
  final List<OrderLine> lines;

  /// Sum of all [lines] totals in paisa.
  final int totalPaisa;

  /// SAP sales document number (`VBELN`); set once the ERP accepts the order.
  final String? erpOrderNumber;

  /// Why the ERP rejected the order (e.g. credit limit); set when rejected.
  final String? rejectionReason;

  /// Set on a resubmission to link it to the rejected original.
  final String? replacesOrderId;

  /// When the rep created the order.
  final DateTime createdAt;

  /// When the order last changed (status, ERP number, ...).
  final DateTime updatedAt;

  /// Returns a copy with the given fields replaced.
  Order copyWith({
    String? clientOrderId,
    String? dealerId,
    OrderStatus? status,
    List<OrderLine>? lines,
    int? totalPaisa,
    String? erpOrderNumber,
    String? rejectionReason,
    String? replacesOrderId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Order(
      clientOrderId: clientOrderId ?? this.clientOrderId,
      dealerId: dealerId ?? this.dealerId,
      status: status ?? this.status,
      lines: lines ?? this.lines,
      totalPaisa: totalPaisa ?? this.totalPaisa,
      erpOrderNumber: erpOrderNumber ?? this.erpOrderNumber,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      replacesOrderId: replacesOrderId ?? this.replacesOrderId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
