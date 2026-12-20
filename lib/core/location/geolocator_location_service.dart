import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'location_service.dart';

/// [LocationService] backed by the device GPS through the `geolocator` plugin.
class GeolocatorLocationService implements LocationService {
  /// Creates the service; it is stateless, so one instance can be shared.
  const GeolocatorLocationService();

  /// High accuracy with a hard 15 s cap: a rep standing in a shop does not
  /// need to wait longer than that for a check-in to decide.
  static const LocationSettings _settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    timeLimit: Duration(seconds: 15),
  );

  @override
  Future<LocationResult> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationServiceDisabled();
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const LocationPermissionDeniedForever();
      }
      if (permission == LocationPermission.denied) {
        return const LocationPermissionDenied();
      }
      if (permission == LocationPermission.unableToDetermine) {
        return const LocationUnavailable(
          'Could not determine the location permission',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: _settings,
      );
      return LocationFix(
        lat: position.latitude,
        lng: position.longitude,
        accuracyM: position.accuracy,
        isMock: position.isMocked,
      );
    } on TimeoutException {
      return const LocationUnavailable('Could not get a GPS fix in time');
    } catch (error) {
      // Web builds and devices without GPS can throw platform errors; a
      // check-in should show a message, never crash the screen.
      return LocationUnavailable('Location is not available: $error');
    }
  }

  @override
  Future<bool> openSettings() => Geolocator.openAppSettings();
}
