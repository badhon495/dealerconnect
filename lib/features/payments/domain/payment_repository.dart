import 'payment.dart';

/// Read/write boundary for dealer payments.
///
/// Screens read drift-backed streams; [recordPayment] is the only write path
/// and stores the payment with its outbox entry together, so the sync engine
/// can push it to the ERP later.
abstract class PaymentRepository {
  /// Stores a confirmed payment and queues it for the ERP.
  ///
  /// [reference] is the wallet's receipt id; [method] says how it was taken.
  Future<Payment> recordPayment({
    required String dealerId,
    required int amountPaisa,
    required String method,
    String? reference,
  });

  /// Streams [dealerId]'s payments, newest first.
  Stream<List<Payment>> watchPaymentsForDealer(String dealerId);
}
