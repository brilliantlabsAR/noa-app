import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/game_repository.dart';

void main() {
  group('GameRepository.parseInAppNotificationId', () {
    test('parses numeric string ids', () {
      expect(GameRepository.parseInAppNotificationId('319'), 319);
      expect(GameRepository.parseInAppNotificationId(' 42 '), 42);
    });

    test('returns null for empty or non-numeric', () {
      expect(GameRepository.parseInAppNotificationId(null), isNull);
      expect(GameRepository.parseInAppNotificationId(''), isNull);
      expect(GameRepository.parseInAppNotificationId('abc'), isNull);
    });
  });
}
