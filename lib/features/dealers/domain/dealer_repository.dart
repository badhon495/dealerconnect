import 'dealer.dart';

/// Read/pull boundary for dealer master data.
///
/// Screens only ever read the drift-backed streams here; [pullFromErp] is the
/// single write path and it copies ERP records into the local database, so the
/// list still works offline.
abstract class DealerRepository {
  /// Streams dealers whose name or area contains [query] (case-insensitive).
  Stream<List<Dealer>> watchDealers({String query = ''});

  /// Streams one dealer, or `null` when the id is unknown.
  Stream<Dealer?> watchDealer(String dealerId);

  /// Pulls dealer master data from the ERP into the local database.
  ///
  /// Throws `ApiException` on transport failures so callers can tell the rep
  /// that saved data is still on screen.
  Future<void> pullFromErp();
}
