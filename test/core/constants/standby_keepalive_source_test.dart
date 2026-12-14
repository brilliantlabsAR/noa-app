import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/device_constants.dart';

void main() {
  group('StandbyKeepaliveSource', () {
    test('charger is a user wake, not a heartbeat', () {
      expect(StandbyKeepaliveSource.charger, 5);
      expect(
        StandbyKeepaliveSource.label(StandbyKeepaliveSource.charger),
        'charger',
      );
      expect(
        StandbyKeepaliveSource.isUserWake(StandbyKeepaliveSource.charger),
        isTrue,
      );
      expect(
        StandbyKeepaliveSource.isHeartbeatOnly(StandbyKeepaliveSource.charger),
        isFalse,
      );
    });

    test('timeout remains heartbeat-only', () {
      expect(
        StandbyKeepaliveSource.isHeartbeatOnly(StandbyKeepaliveSource.timeout),
        isTrue,
      );
      expect(
        StandbyKeepaliveSource.isUserWake(StandbyKeepaliveSource.timeout),
        isFalse,
      );
    });
  });
}
