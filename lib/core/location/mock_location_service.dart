import '../debug/debug_settings.dart';
import 'location_service.dart';

/// [LocationService] that returns the debug panel's mock location.
///
/// Reviewers are not in Dhaka, so the web demo needs a way to "stand" at a
/// dealer; [settings] is a getter so teleporting takes effect immediately.
class MockLocationService implements LocationService {
  /// Creates the service; [accuracyM] is reported as the fix accuracy.
  const MockLocationService({required this.settings, this.accuracyM = 5});

  /// Reads the current debug settings on every request.
  final DebugSettings Function() settings;

  /// Simulated accuracy in metres.
  final double accuracyM;

  @override
  Future<LocationResult> currentPosition() async {
    final mock = settings().mockLocation;
    if (mock == null) {
      return const LocationUnavailable(
        'No mock location set in the demo controls',
      );
    }
    return LocationFix(
      lat: mock.lat,
      lng: mock.lng,
      accuracyM: accuracyM,
      isMock: true,
    );
  }

  @override
  Future<bool> openSettings() async => false;
}
