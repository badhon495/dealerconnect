import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/dealers/data/dealer_repository_impl.dart';
import '../../features/products/data/product_repository_impl.dart';

/// Pulls dealer and product master data into the local database.
///
/// Temporary until Phase 3: SyncEngine.syncNow() replaces this.
final refreshAllProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    await ref.read(dealerRepositoryProvider).pullFromErp();
    await ref.read(productRepositoryProvider).pullFromErp();
  };
});
