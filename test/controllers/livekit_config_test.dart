import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';

void main() {
  test('quick join retries stay at two after token-refetch ladder trim', () {
    expect(LiveKitConfig.quickJoinMaxRetries, 2);
  });
}
