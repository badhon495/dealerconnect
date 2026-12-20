import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../debug/debug_settings.dart';
import 'geolocator_location_service.dart';
import 'location_service.dart';
import 'mock_location_service.dart';

/// The location source the app should use right now.
///
/// Watches the debug settings so turning a mock location on (or off) swaps the
/// service without a restart; the mock reads the latest settings on each call.
final locationServiceProvider = Provider<LocationService>((ref) {
  final settings = ref.watch(debugSettingsProvider);
  if (settings.mockLocation != null) {
    return MockLocationService(
      settings: () => ref.read(debugSettingsProvider),
    );
  }
  return const GeolocatorLocationService();
});
