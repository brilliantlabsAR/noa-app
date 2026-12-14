import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:noa/core/utils/location_consent.dart';

void main() {
  group('LocationConsent.fromOs', () {
    test('services off is off, whatever the permission', () {
      for (final permission in LocationPermission.values) {
        expect(
          LocationConsent.fromOs(serviceEnabled: false, permission: permission),
          LocationConsent.off,
        );
      }
    });

    test('when in use and always are granted', () {
      for (final permission in [
        LocationPermission.whileInUse,
        LocationPermission.always,
      ]) {
        expect(
          LocationConsent.fromOs(serviceEnabled: true, permission: permission),
          LocationConsent.granted,
        );
      }
    });

    test('denied, denied forever and unknown are denied', () {
      for (final permission in [
        LocationPermission.denied,
        LocationPermission.deniedForever,
        LocationPermission.unableToDetermine,
      ]) {
        expect(
          LocationConsent.fromOs(serviceEnabled: true, permission: permission),
          LocationConsent.denied,
        );
      }
    });
  });

  test('wire values and attribute key match the agent contract', () {
    expect(LocationConsent.attributeKey, 'location_consent');
    expect(LocationConsent.granted.wireValue, 'granted');
    expect(LocationConsent.denied.wireValue, 'denied');
    expect(LocationConsent.off.wireValue, 'off');
    expect(LocationConsent.granted.isGranted, isTrue);
    expect(LocationConsent.denied.isGranted, isFalse);
    expect(LocationConsent.off.isGranted, isFalse);
  });
}
