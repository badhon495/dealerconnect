/// Outcome of asking for the device location once.
///
/// A sealed hierarchy so callers must handle every case (permission denied,
/// services off, no fix) instead of reading a possibly-null position.
sealed class LocationResult {
  const LocationResult();
}

/// A usable position from the device or the debug panel.
class LocationFix extends LocationResult {
  /// Creates a fix; [isMock] is true when it came from the debug panel, so the
  /// UI can say the location is simulated.
  const LocationFix({
    required this.lat,
    required this.lng,
    required this.accuracyM,
    required this.isMock,
  });

  /// Latitude in decimal degrees.
  final double lat;

  /// Longitude in decimal degrees.
  final double lng;

  /// Horizontal accuracy estimate in metres.
  final double accuracyM;

  /// Whether this is a simulated fix rather than the device GPS.
  final bool isMock;
}

/// The user declined the permission prompt; asking again may still work.
class LocationPermissionDenied extends LocationResult {
  /// Creates the result.
  const LocationPermissionDenied();
}

/// The user blocked location for good; only the app settings can undo it.
class LocationPermissionDeniedForever extends LocationResult {
  /// Creates the result.
  const LocationPermissionDeniedForever();
}

/// Device location (GPS) is switched off.
class LocationServiceDisabled extends LocationResult {
  /// Creates the result.
  const LocationServiceDisabled();
}

/// Anything else (timeout, unsupported platform, platform error).
class LocationUnavailable extends LocationResult {
  /// Creates the result with a short, user-facing [message].
  const LocationUnavailable(this.message);

  /// What went wrong, worded for a SnackBar.
  final String message;
}

/// Boundary over the device location so tests and the demo panel can swap it.
abstract class LocationService {
  /// Asks for the current position, handling permission along the way.
  Future<LocationResult> currentPosition();

  /// Opens the platform settings where a blocked permission can be changed.
  ///
  /// Returns whether the settings screen could be opened.
  Future<bool> openSettings();
}
