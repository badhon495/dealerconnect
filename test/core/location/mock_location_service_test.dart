import 'package:dealerconnect/core/debug/debug_settings.dart';
import 'package:dealerconnect/core/location/location_service.dart';
import 'package:dealerconnect/core/location/mock_location_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('returns the teleport location as a mock fix', () async {
    final service = MockLocationService(
      settings: () =>
          const DebugSettings(mockLocation: (lat: 23.7937, lng: 90.4066)),
    );

    final result = await service.currentPosition();

    expect(result, isA<LocationFix>());
    final fix = result as LocationFix;
    expect((fix.lat, fix.lng, fix.isMock), (23.7937, 90.4066, true));
  });

  test('reports unavailable when no mock location is set', () async {
    final service = MockLocationService(settings: () => const DebugSettings());

    expect(await service.currentPosition(), isA<LocationUnavailable>());
    expect(await service.openSettings(), isFalse);
  });
}
