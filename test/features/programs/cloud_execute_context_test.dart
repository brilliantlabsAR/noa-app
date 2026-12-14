import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/utils/cloud_execute_context.dart';

void main() {
  group('CloudExecuteContext.withUserTz', () {
    test('always sets tzOffsetMin as an int', () {
      final out = CloudExecuteContext.withUserTz({
        'noaResult': 'hi',
      }, tzOffsetMin: 330);

      expect(out['tzOffsetMin'], 330);
      expect(out['tzOffsetMin'], isA<int>());
      expect(out['noaResult'], 'hi');
      expect(out.containsKey('lat'), isFalse);
      expect(out.containsKey('lon'), isFalse);
      expect(out.containsKey('place'), isFalse);
    });

    test('omits lat/lon unless both are present', () {
      final latOnly = CloudExecuteContext.withUserTz(
        const {},
        tzOffsetMin: 0,
        lat: 1.2,
      );
      expect(latOnly.containsKey('lat'), isFalse);
      expect(latOnly.containsKey('lon'), isFalse);

      final both = CloudExecuteContext.withUserTz(
        const {},
        tzOffsetMin: 0,
        lat: 28.5,
        lon: 77.2,
      );
      expect(both['lat'], 28.5);
      expect(both['lon'], 77.2);
    });

    test('omits blank place', () {
      final blank = CloudExecuteContext.withUserTz(
        const {},
        tzOffsetMin: 60,
        place: '   ',
      );
      expect(blank.containsKey('place'), isFalse);

      final filled = CloudExecuteContext.withUserTz(
        const {},
        tzOffsetMin: 60,
        place: 'Bengaluru, India',
      );
      expect(filled['place'], 'Bengaluru, India');
    });
  });
}
