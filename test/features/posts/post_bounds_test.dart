import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

void main() {
  group('PostBounds.fromMapView', () {
    test('a view panned past the date line wraps into range', () {
      final b = PostBounds.fromMapView(
        south: -18.17,
        west: -194,
        north: 48.56,
        east: -159,
      );
      expect(b.west, closeTo(166, 1e-9));
      expect(b.east, -159);
      expect(b.south, -18.17);
      expect(b.north, 48.56);
    });

    test('east past 180 wraps too', () {
      final b = PostBounds.fromMapView(
        south: 0,
        west: 170,
        north: 10,
        east: 200,
      );
      expect(b.west, 170);
      expect(b.east, closeTo(-160, 1e-9));
    });

    test('a normal box is unchanged', () {
      final b = PostBounds.fromMapView(
        south: 28,
        west: 77,
        north: 29,
        east: 78,
      );
      expect(b.toQuery(), {'south': 28, 'west': 77, 'north': 29, 'east': 78});
    });

    test('the edges themselves stay as they are', () {
      final b = PostBounds.fromMapView(
        south: -90,
        west: -180,
        north: 90,
        east: 180,
      );
      expect(b.west, -180);
      expect(b.east, 180);
    });

    test('a whole world or wider is -180..180', () {
      final b = PostBounds.fromMapView(
        south: -60,
        west: -200,
        north: 70,
        east: 170,
      );
      expect(b.west, -180);
      expect(b.east, 180);
    });

    test('south and north outside ±90 are clamped', () {
      final b = PostBounds.fromMapView(
        south: -95,
        west: 0,
        north: 91,
        east: 10,
      );
      expect(b.south, -90);
      expect(b.north, 90);
    });
  });
}
