import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';

void main() {
  group('parseBlockedIds', () {
    test('reads {"user_ids": [...]}', () {
      expect(
        SafetyRepository.parseBlockedIds({
          'user_ids': ['u2', 'u3'],
        }),
        {'u2', 'u3'},
      );
    });

    test('reads user rows and bare lists', () {
      expect(
        SafetyRepository.parseBlockedIds({
          'blocked_users': [
            {'userId': 'u4', 'name': 'Dana'},
          ],
        }),
        {'u4'},
      );
      expect(SafetyRepository.parseBlockedIds(['u5', 6]), {'u5', '6'});
    });

    test('unknown shapes give an empty set', () {
      expect(SafetyRepository.parseBlockedIds(null), isEmpty);
      expect(SafetyRepository.parseBlockedIds({'count': 0}), isEmpty);
    });
  });

  group('parseSupportEmail', () {
    test('reads {"email": ...}', () {
      expect(
        SafetyRepository.parseSupportEmail({'email': 'hello@brilliant.xyz'}),
        'hello@brilliant.xyz',
      );
    });

    test('no address → null', () {
      expect(SafetyRepository.parseSupportEmail({'email': ''}), isNull);
      expect(SafetyRepository.parseSupportEmail('x'), isNull);
    });
  });

  test('snapshot drops empty fields', () {
    expect(
      const ReportSnapshot(name: ' Zed ', text: '', imageUrl: null).toJson(),
      {'name': 'Zed'},
    );
  });
}
