import '../../../core/db/app_database.dart' as db;
import '../../../core/erp/odata.dart';
import '../domain/order.dart';

/// Builds the OData order payload that `ErpApi.submitOrder` posts.
///
/// The shape matches a Gateway `SalesOrderSet` create: header fields plus a
/// `to_Items` navigation list of line items. `KWMENG` is an integer string
/// because the ERP only sells whole packs; `NETPR` uses SAP's decimal format.
Map<String, Object?> orderToSapDto(Order order) {
  return <String, Object?>{
    'KUNNR': order.dealerId,
    'ZZCLIENT_ID': order.clientOrderId,
    'to_Items': order.lines
        .map(
          (line) => <String, Object?>{
            'MATNR': line.sku,
            'KWMENG': line.quantity.toString(),
            'NETPR': formatPaisaAsSapAmount(line.unitPricePaisa),
          },
        )
        .toList(growable: false),
  };
}

/// Reads the ERP sales document number (`VBELN`) from a submit-order response.
///
/// Throws [FormatException] when the envelope or the number is missing, so a
/// malformed reply is never stored as an "accepted" order.
String parseOrderResponse(Map<String, Object?> json) {
  final entity = unwrapEntity(json);
  final vbeln = entity['VBELN']?.toString().trim();
  if (vbeln == null || vbeln.isEmpty) {
    throw FormatException('ERP order response has no VBELN: $json');
  }
  return vbeln;
}

/// Rebuilds an [Order] from its `orders` row and its `order_lines` rows.
///
/// [lines] are expected in the order the DAO read them (by line id), which is
/// the order the rep added them.
Order orderFromRows(db.Order row, List<db.OrderLine> lines) {
  return Order(
    clientOrderId: row.id,
    dealerId: row.dealerId,
    status: OrderStatus.byName(row.status),
    lines: lines
        .map(
          (line) => OrderLine(
            sku: line.sku,
            productName: line.productName,
            quantity: line.quantity,
            unitPricePaisa: line.unitPricePaisa,
            lineTotalPaisa: line.lineTotalPaisa,
          ),
        )
        .toList(growable: false),
    totalPaisa: row.totalPaisa,
    erpOrderNumber: row.erpOrderNumber,
    rejectionReason: row.rejectionReason,
    replacesOrderId: row.replacesOrderId,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );
}
