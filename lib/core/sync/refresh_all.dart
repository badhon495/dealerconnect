import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dealers/data/dealer_repository_impl.dart';
import '../../features/products/data/product_repository_impl.dart';

/// Pulls dealer and product master data into the local database.
///
/// Used by `SyncEngine.pull` after the outbox has been pushed, so dealer
/// balances reflect just-synced orders and payments.
final refreshAllProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    await ref.read(dealerRepositoryProvider).pullFromErp();
    await ref.read(productRepositoryProvider).pullFromErp();
  };
});
