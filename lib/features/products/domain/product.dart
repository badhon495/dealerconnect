/// A paint product (a SAP material master record) as the app uses it.
///
/// The QR payload defaults to the SKU, so scanning a product label resolves to
/// the same [sku] that manual entry uses.
class Product {
  /// Creates a product; every field is required because the order screen
  /// cannot price or label a line without them.
  const Product({
    required this.sku,
    required this.name,
    required this.unit,
    required this.pricePaisa,
    required this.qrPayload,
  });

  /// Material number (`MATNR`), e.g. `DC-EXT-004`.
  final String sku;

  /// Material description (`MAKTX`).
  final String name;

  /// Base unit of measure (`MEINS`): `L`, `KG` or `PC`.
  final String unit;

  /// Net price per unit (`NETPR`) in paisa.
  final int pricePaisa;

  /// Text encoded in the product's QR code; normally the SKU.
  final String qrPayload;
}
