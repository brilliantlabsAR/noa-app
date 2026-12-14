import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';

void main() {
  group('mapLocationStreamAllowed', () {
    test('runs with the app in front and the Home map on screen', () {
      expect(
        mapLocationStreamAllowed(
          foreground: true,
          mapSurfaceActive: true,
          motionFreezesMap: false,
        ),
        isTrue,
      );
    });

    test('stops in the background even with the map on screen', () {
      expect(
        mapLocationStreamAllowed(
          foreground: false,
          mapSurfaceActive: true,
          motionFreezesMap: false,
        ),
        isFalse,
      );
    });

    test('stops when the Home map is off screen', () {
      expect(
        mapLocationStreamAllowed(
          foreground: true,
          mapSurfaceActive: false,
          motionFreezesMap: false,
        ),
        isFalse,
      );
    });

    test('stops while motion freezes the map', () {
      expect(
        mapLocationStreamAllowed(
          foreground: true,
          mapSurfaceActive: true,
          motionFreezesMap: true,
        ),
        isFalse,
      );
    });
  });
}
