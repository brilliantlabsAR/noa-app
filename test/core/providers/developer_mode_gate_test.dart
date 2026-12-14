import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';

void main() {
  group('developerModeAllowedFor', () {
    test('prod release build cannot unlock', () {
      expect(developerModeAllowedFor(debug: false, flavor: 'prod'), isFalse);
    });

    test('dev release build (TestFlight / internal) can unlock', () {
      expect(developerModeAllowedFor(debug: false, flavor: 'dev'), isTrue);
    });

    test('debug build can unlock in any flavour', () {
      expect(developerModeAllowedFor(debug: true, flavor: 'prod'), isTrue);
    });
  });
}
