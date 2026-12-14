import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/quota_api_error.dart';

void main() {
  group('isQuotaExceededApiError', () {
    test('detects HTTP 402', () {
      final error = ApiException(
        type: ApiExceptionType.forbidden,
        message: 'Daily encounter limit reached',
        statusCode: 402,
        errorCode: quotaExceededErrorCode,
      );
      expect(isQuotaExceededApiError(error), isTrue);
      expect(quotaExceededMessage(error), 'Daily encounter limit reached');
    });

    test('detects quota_exceeded error code', () {
      final error = ApiException(
        type: ApiExceptionType.forbidden,
        message: 'Quota exceeded',
        statusCode: 400,
        errorCode: quotaExceededErrorCode,
      );
      expect(isQuotaExceededApiError(error), isTrue);
    });

    test('returns false for unrelated errors', () {
      final error = ApiException.notFound('Not found');
      expect(isQuotaExceededApiError(error), isFalse);
    });
  });
}
