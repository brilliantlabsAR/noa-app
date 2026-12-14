import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/embedding_validation.dart';

void main() {
  group('checkEmbedding', () {
    test('accepts a healthy normalised vector', () {
      final check = checkEmbedding([0.1, -0.2, 0.3, 0.4]);
      expect(check.isUsable, isTrue);
      expect(check.hasNonFinite, isFalse);
      expect(check.looksLikeDecodeMismatch, isFalse);
      expect(check.diagnosis, 'ok');
    });

    test('rejects an all-NaN vector as a model problem', () {
      final check = checkEmbedding(List<double>.filled(768, double.nan));
      expect(check.isUsable, isFalse);
      expect(check.nonFiniteCount, 768);
      expect(check.diagnosis, contains('model output, not decoding'));
    });

    test('reports the first bad index on a partially bad vector', () {
      final check = checkEmbedding([0.1, 0.2, double.infinity, 0.4]);
      expect(check.isUsable, isFalse);
      expect(check.nonFiniteCount, 1);
      expect(check.firstNonFiniteIndex, 2);
      expect(check.diagnosis, contains('first at index 2'));
    });

    test('flags implausible magnitudes as a decode mismatch', () {
      final check = checkEmbedding([1e12, -3e11, 5e10]);
      expect(check.hasNonFinite, isFalse);
      expect(check.looksLikeDecodeMismatch, isTrue);
      expect(check.diagnosis, contains('dtype and endianness'));
    });

    test('rejects an all-zero vector as empty inference', () {
      final check = checkEmbedding(List<double>.filled(8, 0));
      expect(check.isUsable, isFalse);
      expect(check.l2Norm, 0);
      expect(check.diagnosis, contains('no signal'));
    });

    test('handles an empty vector', () {
      final check = checkEmbedding(const []);
      expect(check.isEmpty, isTrue);
      expect(check.isUsable, isFalse);
      expect(check.diagnosis, 'empty vector');
    });

    test('norm ignores non-finite components', () {
      final check = checkEmbedding([3.0, double.nan, 4.0]);
      expect(check.l2Norm, closeTo(5.0, 1e-9));
      expect(check.maxAbsComponent, 4.0);
    });
  });
}
