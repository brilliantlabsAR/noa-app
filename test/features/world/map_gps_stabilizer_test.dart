import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/map_gps_stabilizer.dart';

void main() {
  const originLat = 40.0;
  const originLng = -74.0;

  /// ~1° latitude ≈ 111_320 m.
  double latOffsetMeters(double meters) => meters / 111320.0;

  group('MapGpsStabilizer.shouldAcceptFix', () {
    test('accepts the first fix', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: null,
          lastLng: null,
          lastAccuracyMeters: 0,
          lat: originLat,
          lng: originLng,
          accuracyMeters: 12,
          speedMps: 0,
        ),
        isTrue,
      );
    });

    test('accepts first live fix after a persisted seed with no accuracy', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: originLat,
          lastLng: originLng,
          lastAccuracyMeters: 0,
          lat: originLat + latOffsetMeters(20),
          lng: originLng,
          accuracyMeters: 10,
          speedMps: 0,
        ),
        isTrue,
      );
    });

    test('rejects sitting-still urban GPS jitter', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: originLat,
          lastLng: originLng,
          lastAccuracyMeters: 18,
          lat: originLat + latOffsetMeters(15),
          lng: originLng,
          accuracyMeters: 22,
          speedMps: 0.1,
        ),
        isFalse,
      );
    });

    test('accepts a real walk while sitting hold is off', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: originLat,
          lastLng: originLng,
          lastAccuracyMeters: 12,
          lat: originLat + latOffsetMeters(50),
          lng: originLng,
          accuracyMeters: 10,
          speedMps: 0,
        ),
        isTrue,
      );
    });

    test('walking accepts a 15 m step', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: originLat,
          lastLng: originLng,
          lastAccuracyMeters: 8,
          lat: originLat + latOffsetMeters(15),
          lng: originLng,
          accuracyMeters: 8,
          speedMps: 1.4,
        ),
        isTrue,
      );
    });

    test('walking rejects a worse fix inside the old accuracy circle', () {
      expect(
        MapGpsStabilizer.shouldAcceptFix(
          lastLat: originLat,
          lastLng: originLng,
          lastAccuracyMeters: 20,
          lat: originLat + latOffsetMeters(8),
          lng: originLng,
          accuracyMeters: 35,
          speedMps: 1.4,
        ),
        isFalse,
      );
    });
  });

  group('MapGpsStabilizer.blendToward', () {
    test('eases small jumps', () {
      final blended = MapGpsStabilizer.blendToward(
        lastLat: 0,
        lastLng: 0,
        lat: 10,
        lng: 10,
        distanceMeters: 40,
        alpha: 0.4,
      );
      expect(blended.lat, closeTo(4, 0.001));
      expect(blended.lng, closeTo(4, 0.001));
    });

    test('snaps large teleports', () {
      final blended = MapGpsStabilizer.blendToward(
        lastLat: 0,
        lastLng: 0,
        lat: 10,
        lng: 10,
        distanceMeters: 200,
      );
      expect(blended.lat, 10);
      expect(blended.lng, 10);
    });
  });
}
