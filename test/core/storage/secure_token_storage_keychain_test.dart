import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/secure_token_storage.dart';

void main() {
  test('Keychain locked before first unlock is recognised', () {
    // Exact shape from the Crashlytics report (getRefreshToken at launch).
    final locked = PlatformException(
      code: 'Unexpected security result code',
      message: 'Code: -25308, Message: User interaction is not allowed.',
      details: -25308,
    );
    expect(SecureTokenStorage.isKeychainUnavailable(locked), isTrue);
  });

  test('other Keychain and non-platform errors are not treated as locked', () {
    final notFound = PlatformException(
      code: 'Unexpected security result code',
      message: 'Code: -25300, Message: The specified item could not be found.',
      details: -25300,
    );
    expect(SecureTokenStorage.isKeychainUnavailable(notFound), isFalse);
    expect(SecureTokenStorage.isKeychainUnavailable(StateError('x')), isFalse);
  });
}
