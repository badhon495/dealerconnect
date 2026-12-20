import '../../dealers/domain/dealer.dart';
import 'check_in_result.dart';
import 'visit.dart';

/// Read/write boundary for dealer check-ins.
///
/// Screens read drift-backed streams; [checkIn] is the only write path and it
/// stores the visit and its outbox entry together, so the sync engine can push
/// it later.
abstract class VisitRepository {
  /// Streams [dealerId]'s check-ins, newest first.
  Stream<List<Visit>> watchVisitsForDealer(String dealerId);

  /// Measures the rep's position against [dealer] and, when within
  /// [checkInRadiusMeters], stores the visit and queues it for the ERP.
  Future<CheckInResult> checkIn(Dealer dealer);
}
