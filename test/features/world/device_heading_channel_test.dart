import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/device_heading_channel.dart';

void main() {
  group('resolveDeviceHeadingDeg', () {
    test('uses the true heading when valid', () {
      expect(
        resolveDeviceHeadingDeg(
          magneticDeg: 10,
          trueDeg: 25,
          declinationDeg: 3,
        ),
        closeTo(25, 1e-9),
      );
    });

    test('falls back to magnetic when the true heading is invalid', () {
      expect(
        resolveDeviceHeadingDeg(magneticDeg: 10, trueDeg: -1),
        closeTo(10, 1e-9),
      );
    });

    test('adds an east declination to magnetic', () {
      expect(
        resolveDeviceHeadingDeg(magneticDeg: 100, declinationDeg: 12.5),
        closeTo(112.5, 1e-9),
      );
    });

    test('subtracts a west declination and wraps below zero', () {
      expect(
        resolveDeviceHeadingDeg(magneticDeg: 5, declinationDeg: -10),
        closeTo(355, 1e-9),
      );
    });

    test('wraps Android -180..180 azimuths into 0..360', () {
      expect(
        resolveDeviceHeadingDeg(magneticDeg: -90, declinationDeg: 2),
        closeTo(272, 1e-9),
      );
      expect(resolveDeviceHeadingDeg(magneticDeg: -180), closeTo(180, 1e-9));
    });

    test('wraps past 360 (iOS landscape offset)', () {
      expect(
        resolveDeviceHeadingDeg(magneticDeg: 0, trueDeg: 350 + 90),
        closeTo(80, 1e-9),
      );
    });
  });

  group('parseDeviceHeadingEvent', () {
    test('Android event with declination and accuracy', () {
      final s = parseDeviceHeadingEvent(<String, Object?>{
        'magnetic': -45.0,
        'declination': 4.0,
        'accuracy': 15.0,
      });
      expect(s, isNotNull);
      expect(s!.heading, closeTo(319, 1e-9));
      expect(s.accuracy, 15);
    });

    test('Android event before a location is known stays magnetic', () {
      final s = parseDeviceHeadingEvent(<String, Object?>{
        'magnetic': 30.0,
        'declination': null,
        'accuracy': null,
      });
      expect(s!.heading, closeTo(30, 1e-9));
      expect(s.accuracy, isNull);
    });

    test('iOS event prefers true heading', () {
      final s = parseDeviceHeadingEvent(<String, Object?>{
        'magnetic': 200.0,
        'true': 190.0,
        'accuracy': 10.0,
      });
      expect(s!.heading, closeTo(190, 1e-9));
      expect(s.accuracy, 10);
    });

    test('integer values from the codec are accepted', () {
      final s = parseDeviceHeadingEvent(<String, Object?>{
        'magnetic': 90,
        'accuracy': 30,
      });
      expect(s!.heading, closeTo(90, 1e-9));
      expect(s.accuracy, 30);
    });

    test('negative accuracy means unknown', () {
      final s = parseDeviceHeadingEvent(<String, Object?>{
        'magnetic': 90.0,
        'accuracy': -1.0,
      });
      expect(s!.accuracy, isNull);
    });

    test('drops events without a usable magnetic heading', () {
      expect(parseDeviceHeadingEvent(null), isNull);
      expect(parseDeviceHeadingEvent(<double>[1, 2, 3]), isNull);
      expect(parseDeviceHeadingEvent(<String, Object?>{'true': 10.0}), isNull);
      expect(
        parseDeviceHeadingEvent(<String, Object?>{'magnetic': double.nan}),
        isNull,
      );
    });
  });
}
