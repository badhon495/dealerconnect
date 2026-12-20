import 'dart:math' as math;

/// Mean Earth radius in metres used by [haversineMeters].
const double earthRadiusMeters = 6371008.8;

/// Great-circle distance between two coordinates, in metres.
///
/// Uses the haversine formula, which is accurate enough for the 200 m
/// check-in radius and needs no projection library.
double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  final dLat = _toRadians(lat2 - lat1);
  final dLng = _toRadians(lng2 - lng1);
  final sinLat = math.sin(dLat / 2);
  final sinLng = math.sin(dLng / 2);
  final a =
      sinLat * sinLat +
      math.cos(_toRadians(lat1)) *
          math.cos(_toRadians(lat2)) *
          sinLng *
          sinLng;
  // asin is undefined past 1, which only happens through rounding.
  return 2 * earthRadiusMeters * math.asin(math.min(1, math.sqrt(a)));
}

/// Short human label for a distance: `85 m` below a kilometre, else `3.4 km`.
String formatDistance(double meters) {
  final safe = meters.isFinite && meters > 0 ? meters : 0.0;
  if (safe < 1000) {
    return '${safe.round()} m';
  }
  return '${(safe / 1000).toStringAsFixed(1)} km';
}

double _toRadians(double degrees) => degrees * math.pi / 180;
