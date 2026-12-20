import '../../../core/location/location_service.dart';
import 'visit.dart';

/// How close a rep must be to a dealer to check in, in metres.
const double checkInRadiusMeters = 200;

/// Outcome of a check-in attempt at a dealer.
sealed class CheckInResult {
  const CheckInResult();
}

/// The rep was close enough; the [visit] is stored and queued for the ERP.
class CheckInAccepted extends CheckInResult {
  /// Creates the result for the stored [visit].
  const CheckInAccepted(this.visit);

  /// The visit that was written to the local database.
  final Visit visit;
}

/// The rep is outside [checkInRadiusMeters]; [distanceM] is how far away.
class CheckInTooFar extends CheckInResult {
  /// Creates the result with the measured distance.
  const CheckInTooFar(this.distanceM);

  /// Distance from the dealer in metres.
  final double distanceM;
}

/// No usable position was available; [location] says why.
class CheckInNoLocation extends CheckInResult {
  /// Creates the result carrying the location failure.
  const CheckInNoLocation(this.location);

  /// The failure returned by the location service.
  final LocationResult location;
}

/// The dealer has no coordinates, so distance cannot be measured.
class CheckInDealerHasNoCoordinates extends CheckInResult {
  /// Creates the result.
  const CheckInDealerHasNoCoordinates();
}
