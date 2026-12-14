import 'dart:typed_data';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/map_country_grid.dart';

void main() {
  // The real file the app ships.
  final grid = MapCountryGrid.decode(
    File(MapCountryGrid.assetPath).readAsBytesSync(),
  );

  test('cities are land, open sea is not', () {
    for (final (name, lat, lng) in [
      ('Delhi', 28.61, 77.21),
      ('London', 51.51, -0.13),
      ('New York', 40.71, -74.0),
      ('San Francisco', 37.77, -122.42),
      ('Manila', 14.60, 120.98),
      ('Singapore', 1.35, 103.82),
      ('Tokyo', 35.68, 139.69),
      ('Mumbai', 19.08, 72.88),
    ]) {
      expect(grid.isLand(lat, lng), isTrue, reason: name);
    }
    for (final (name, lat, lng) in [
      ('Pacific', 0.0, -150.0),
      ('Atlantic', 30.0, -40.0),
      ('Indian Ocean', -20.0, 80.0),
      ('South China Sea', 15.0, 115.0),
    ]) {
      expect(grid.isLand(lat, lng), isFalse, reason: name);
    }
  });

  test('places in one country share its number; neighbours differ', () {
    final us = grid.countryAt(40.71, -74.0);
    expect(grid.countryAt(37.77, -122.42), us, reason: 'SF and NY');
    expect(grid.countryAt(41.88, -87.63), us, reason: 'Chicago');
    final india = grid.countryAt(28.61, 77.21);
    expect(grid.countryAt(19.08, 72.88), india, reason: 'Mumbai and Delhi');
    expect(india, isNot(us));
    expect(grid.countryAt(24.86, 67.0), isNot(india), reason: 'Karachi');
    expect(grid.countryAt(51.51, -0.13), isNot(grid.countryAt(48.86, 2.35)));
    expect(grid.countryAt(1.35, 103.82), isNot(grid.countryAt(3.14, 101.69)));
  });

  test('a broken file is refused', () {
    expect(
      () => MapCountryGrid.decode(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });
}
