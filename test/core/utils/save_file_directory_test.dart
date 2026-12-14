import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/save_file_directory.dart';

void main() {
  group('SaveFileDirectory.normalizeChoice', () {
    test('defaults empty to documents', () {
      expect(SaveFileDirectory.normalizeChoice(null), 'documents');
      expect(SaveFileDirectory.normalizeChoice(''), 'documents');
    });

    test('accepts known directory values', () {
      expect(SaveFileDirectory.normalizeChoice('downloads'), 'downloads');
      expect(SaveFileDirectory.normalizeChoice('DOCUMENTS'), 'documents');
      expect(SaveFileDirectory.normalizeChoice(' temp '), 'temp');
    });

    test('falls back unknown values to documents', () {
      expect(SaveFileDirectory.normalizeChoice('Pictures'), 'documents');
    });
  });
}
