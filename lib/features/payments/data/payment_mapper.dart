import '../../../core/db/app_database.dart' as db;
import '../../../core/erp/odata.dart';
import '../domain/payment.dart';

/// Builds the OData payment payload that `ErpApi.submitPayment` posts.
///
/// Mirrors a Gateway `PaymentSet` create: the dealer, the client-side key used
/// for idempotency, the amount in SAP's decimal format and the wallet receipt.
Map<String, Object?> paymentToSapDto(Payment payment) {
  return <String, Object?>{
    'KUNNR': payment.dealerId,
    'ZZCLIENT_ID': payment.id,
    'WRBTR': formatPaisaAsSapAmount(payment.amountPaisa),
    'ZZREF': payment.reference,
  };
}

/// Rebuilds a [Payment] from its `payments` row.
Payment paymentFromRow(db.Payment row) {
  return Payment(
    id: row.id,
    dealerId: row.dealerId,
    amountPaisa: row.amountPaisa,
    method: row.method,
    reference: row.reference,
    status: PaymentStatus.byName(row.status),
    createdAt: row.createdAt,
  );
}
