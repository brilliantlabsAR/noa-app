import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/user_prefs.dart';

void main() {
  test('store (prod) builds do not capture logs unless turned on', () {
    expect(UserPrefs.releaseLogCaptureDefaultFor('prod'), isFalse);
  });

  test('dev (tester) builds capture logs by default', () {
    expect(UserPrefs.releaseLogCaptureDefaultFor('dev'), isTrue);
  });
}
