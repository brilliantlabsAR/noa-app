part of '../livekit_controller.dart';

// =============================================================================
// Location Handler — LiveKit `user_location` publish (driven by coordinator).
// =============================================================================

mixin _LiveKitLocationHandler on _$LiveKitController {
  Room? get _room;

  bool _locationPublishInFlight = false;
  double? _geocodedLat;
  double? _geocodedLon;
  String? _cachedPlace;

  String get _locationPlaceSource => Platform.isIOS ? 'apple' : 'android';

  /// Sets the `location_consent` participant attribute (merged with the
  /// other attributes). Returns false when the room is not connected.
  Future<bool> publishLocationConsent(LocationConsent consent) async {
    final room = _room;
    final local = room?.localParticipant;
    if (room == null ||
        local == null ||
        room.connectionState != ConnectionState.connected) {
      return false;
    }
    try {
      await local.setAttributes({
        LocationConsent.attributeKey: consent.wireValue,
      });
      _log.info('[LOCATION] location_consent=${consent.wireValue}');
      return true;
    } catch (e, st) {
      _log.fine('[LOCATION] location_consent set failed: $e', e, st);
      return false;
    }
  }

  /// Publishes a GPS fix on the `user_location` text topic. True once sent;
  /// false when nothing went out (another send in flight, room not up), so
  /// the caller does not count it as delivered.
  ///
  /// Called by [LocationUpdateCoordinator] on the shared 60s tick (and on room
  /// connect). Does not fetch GPS itself.
  Future<bool> publishUserLocationFix(Position position) async {
    if (_locationPublishInFlight) {
      return false;
    }
    final room = _room;
    final local = room?.localParticipant;
    if (room == null ||
        local == null ||
        room.connectionState != ConnectionState.connected) {
      return false;
    }

    // Only the agent receives the user's location, never another participant.
    final agents = liveKitAgentIdentities(room);
    if (agents.isEmpty) {
      return false;
    }

    _locationPublishInFlight = true;
    try {
      final geocoded = await _reverseGeocodePlace(position);
      final payload = <String, dynamic>{
        'lat': position.latitude,
        'lon': position.longitude,
        'ts': position.timestamp.millisecondsSinceEpoch,
      };

      if (position.accuracy > 0) {
        payload['accuracy_m'] = position.accuracy;
      }
      if (position.altitude != 0.0) {
        payload['altitude_m'] = position.altitude;
      }
      if (position.speed >= 0) {
        payload['speed_mps'] = position.speed;
      }
      if (position.heading >= 0) {
        payload['heading_deg'] = position.heading;
      }
      if (geocoded != null) {
        payload['place'] = geocoded;
        payload['place_source'] = _locationPlaceSource;
      }

      await local.sendText(
        jsonEncode(payload),
        options: SendTextOptions(
          topic: LiveKitConfig.userLocationTopic,
          compress: false,
          destinationIdentities: agents,
        ),
      );

      // Coordinates only in debug builds: tester log capture keeps logs.
      _log.info(
        kDebugMode
            ? '[LOCATION] Published user_location '
                  '(${position.latitude.toStringAsFixed(4)}, '
                  '${position.longitude.toStringAsFixed(4)})'
            : '[LOCATION] Published user_location',
      );
      return true;
    } catch (e, st) {
      _log.fine('[LOCATION] Publish failed (non-fatal): $e', e, st);
      rethrow;
    } finally {
      _locationPublishInFlight = false;
    }
  }

  Future<String?> _reverseGeocodePlace(Position position) async {
    final cachedLat = _geocodedLat;
    final cachedLon = _geocodedLon;
    final cachedPlace = _cachedPlace;
    if (cachedLat != null &&
        cachedLon != null &&
        cachedPlace != null &&
        Geolocator.distanceBetween(
              cachedLat,
              cachedLon,
              position.latitude,
              position.longitude,
            ) <
            200) {
      return cachedPlace;
    }

    try {
      final placemarks = await geocoding.placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (placemarks.isEmpty) {
        return null;
      }
      final placemark = placemarks.first;
      final parts = <String>[];

      void add(String? value) {
        if (value == null || value.trim().isEmpty) {
          return;
        }
        if (parts.contains(value)) {
          return;
        }
        parts.add(value.trim());
      }

      add(placemark.name);
      if (placemark.street != placemark.name) {
        add(placemark.street);
      }
      add(placemark.subLocality);
      add(placemark.locality);
      add(placemark.administrativeArea);
      add(placemark.postalCode);
      add(placemark.country);

      if (parts.isEmpty) {
        return null;
      }
      final place = parts.join(', ');
      _geocodedLat = position.latitude;
      _geocodedLon = position.longitude;
      _cachedPlace = place;
      return place;
    } catch (e) {
      _log.fine('[LOCATION] Reverse geocode failed: $e');
      return null;
    }
  }
}
