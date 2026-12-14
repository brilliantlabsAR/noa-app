import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/core/utils/location_consent.dart';

final _log = Logger("Location");

/// Cached-fix + reverse-geocode helpers.
///
/// Never opens its own GPS stream — the map notifier and
/// [LocationUpdateCoordinator] already keep the OS last-known fix fresh.
/// Permission prompts live in [LocationGate] / [PermissionService].
class Location {
  /// OS last-known fix, or null unless [LocationConsent.granted]. With
  /// services off the OS can still hand back an old cached fix.
  static Future<Position?> lastKnownPosition() async {
    final consent = await LocationConsent.current();
    if (!consent.isGranted) {
      _log.info("location consent ${consent.wireValue}. Won't use location");
      return null;
    }
    return Geolocator.getLastKnownPosition();
  }

  /// [lastKnownPosition] only when it is at most [maxAge] old and, when
  /// [maxAccuracyMeters] is set, at least that accurate.
  static Future<Position?> freshLastKnownPosition({
    Duration maxAge = LocationConstants.lastKnownMaxAge,
    double? maxAccuracyMeters,
  }) async {
    try {
      final pos = await lastKnownPosition();
      if (pos == null) {
        return null;
      }
      if (DateTime.now().difference(pos.timestamp) > maxAge) {
        return null;
      }
      if (maxAccuracyMeters != null &&
          (pos.accuracy <= 0 || pos.accuracy > maxAccuracyMeters)) {
        return null;
      }
      return pos;
    } catch (e) {
      _log.fine('fresh last-known fix failed: $e');
      return null;
    }
  }

  /// A fix to pin something where the user stands: the cached fix when it
  /// passes [maxAge] / [maxAccuracyMeters], else one new best-accuracy fix
  /// (up to the settings' 8 s time limit). Null when permission is missing
  /// or no fix arrives.
  static Future<Position?> precisePosition({
    required Duration maxAge,
    required double maxAccuracyMeters,
  }) async {
    final cached = await freshLastKnownPosition(
      maxAge: maxAge,
      maxAccuracyMeters: maxAccuracyMeters,
    );
    if (cached != null) {
      return cached;
    }
    try {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: LocationConstants.preciseGpsSettings(),
      );
      _log.info('precise fix accuracy=${pos.accuracy.toStringAsFixed(0)} m');
      return pos;
    } catch (e) {
      _log.info('precise fix failed: $e');
      return null;
    }
  }

  /// City name for cards (no street, district or postcode). Falls back to
  /// the next larger area when the place has no city; empty when unknown.
  static Future<String> getCityName(double latitude, double longitude) async {
    final placemark = (await geocoding.placemarkFromCoordinates(
      latitude,
      longitude,
    )).first;
    for (final part in [
      placemark.locality,
      placemark.subAdministrativeArea,
      placemark.administrativeArea,
      placemark.country,
    ]) {
      final text = part?.trim() ?? '';
      if (text.isNotEmpty) {
        return text;
      }
    }
    return '';
  }

  static Future<String> getAddress(double latitude, double longitude) async {
    String appendComma(String string) {
      if (string != "") {
        string += ", ";
      }
      return string;
    }

    try {
      _log.info(
        "Using co-ordinates: Latitude: $latitude, longitude: $longitude",
      );

      final geocoding.Placemark placemark =
          (await geocoding.placemarkFromCoordinates(latitude, longitude)).first;

      String returnString = "";

      if (placemark.name != null) {
        returnString += placemark.name!;
      }

      if (placemark.street != null && placemark.street != placemark.name) {
        returnString = appendComma(returnString);
        returnString += placemark.street!;
      }

      if (placemark.subLocality != null) {
        returnString = appendComma(returnString);
        returnString += placemark.subLocality!;
      }

      if (placemark.locality != null) {
        returnString = appendComma(returnString);
        returnString += placemark.locality!;
      }

      if (placemark.postalCode != null) {
        returnString = appendComma(returnString);
        returnString += placemark.postalCode!;
      }

      if (placemark.country != null) {
        returnString = appendComma(returnString);
        returnString += placemark.country!;
      }

      return returnString;
    } catch (error) {
      _log.warning("Could not get location: $error");
      return Future.error(error);
    }
  }
}
