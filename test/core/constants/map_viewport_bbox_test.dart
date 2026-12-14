import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';

void main() {
  group('MapViewportConstants.bboxAround', () {
    test('local box is unchanged near the equator', () {
      final bbox = MapViewportConstants.bboxAround(lat: 28.5, lng: 77.2);
      expect(bbox.n, greaterThan(28.5));
      expect(bbox.s, lessThan(28.5));
      expect(bbox.e, greaterThan(77.2));
      expect(bbox.w, lessThan(77.2));
    });

    test('World box near the pole stays inside real coordinates', () {
      // Tester log 2026-10-01: centre 85.000,85.492 sent maxLat=111.9 and
      // minLng=-223.7 and the server failed the request.
      final bbox = MapViewportConstants.bboxAround(
        lat: 85.0,
        lng: 85.492,
        halfSpanMeters: MapViewportConstants.worldPresenceHalfSpanMeters,
      );
      expect(bbox.n, 90.0);
      expect(bbox.s, greaterThanOrEqualTo(-90.0));
      expect(bbox.w, -180.0);
      expect(bbox.e, 180.0);
    });

    test('World box near the date line is clamped, not wrapped', () {
      final bbox = MapViewportConstants.bboxAround(
        lat: 10.0,
        lng: 175.0,
        halfSpanMeters: MapViewportConstants.worldPresenceHalfSpanMeters,
      );
      expect(bbox.e, 180.0);
      expect(bbox.w, greaterThanOrEqualTo(-180.0));
      expect(bbox.w, lessThan(175.0));
    });
  });
}
