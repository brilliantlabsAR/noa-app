import 'package:flutter_test/flutter_test.dart';

/// Mirrors [SettingsAccountSection] display rules for regression.
String settingsDisplayEmail({
  required bool isLoggedIn,
  required String profileEmail,
  required String appEmail,
}) {
  if (!isLoggedIn) {
    return 'Not logged in';
  }
  final resolved = profileEmail.trim().isNotEmpty
      ? profileEmail.trim()
      : appEmail.trim();
  return resolved.isNotEmpty ? resolved : '—';
}

void main() {
  test('logged out always shows Not logged in', () {
    expect(
      settingsDisplayEmail(
        isLoggedIn: false,
        profileEmail: 'a@b.com',
        appEmail: '',
      ),
      'Not logged in',
    );
  });

  test('logged in with empty email shows em dash not Not logged in', () {
    expect(
      settingsDisplayEmail(isLoggedIn: true, profileEmail: '', appEmail: ''),
      '—',
    );
  });

  test('logged in prefers profile email then app email', () {
    expect(
      settingsDisplayEmail(
        isLoggedIn: true,
        profileEmail: 'p@x.com',
        appEmail: 'a@x.com',
      ),
      'p@x.com',
    );
    expect(
      settingsDisplayEmail(
        isLoggedIn: true,
        profileEmail: '',
        appEmail: 'a@x.com',
      ),
      'a@x.com',
    );
  });
}
