import 'package:geolocator/geolocator.dart';

/// Location consent sent to the voice agent as the LiveKit participant
/// attribute [attributeKey]. The agent uses location only when [granted];
/// the app sends no location at all otherwise.
enum LocationConsent {
  /// Permission granted and location services on.
  granted('granted'),

  /// Permission not granted ("Not now", denied, or denied forever).
  denied('denied'),

  /// Location services are off on the phone.
  off('off');

  const LocationConsent(this.wireValue);

  /// LiveKit participant attribute key.
  static const String attributeKey = 'location_consent';

  /// Value sent in the attribute.
  final String wireValue;

  bool get isGranted => this == LocationConsent.granted;

  /// Maps the OS state to a consent value. Services off wins over permission.
  static LocationConsent fromOs({
    required bool serviceEnabled,
    required LocationPermission permission,
  }) {
    if (!serviceEnabled) {
      return LocationConsent.off;
    }
    switch (permission) {
      case LocationPermission.always:
      case LocationPermission.whileInUse:
        return LocationConsent.granted;
      case LocationPermission.denied:
      case LocationPermission.deniedForever:
      case LocationPermission.unableToDetermine:
        return LocationConsent.denied;
    }
  }

  /// Reads the current OS state.
  static Future<LocationConsent> current() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    final permission = await Geolocator.checkPermission();
    return fromOs(serviceEnabled: serviceEnabled, permission: permission);
  }
}
