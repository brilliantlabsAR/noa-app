import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/state/app_state.dart';

void main() {
  group('AppState.isLoggedIn', () {
    test('true for authenticated and onboarding', () {
      expect(
        const AppState(authStatus: AppAuthStatus.authenticated).isLoggedIn,
        isTrue,
      );
      expect(
        const AppState(authStatus: AppAuthStatus.onboarding).isLoggedIn,
        isTrue,
      );
    });

    test('false for unauthenticated and auth flows', () {
      expect(
        const AppState(authStatus: AppAuthStatus.unauthenticated).isLoggedIn,
        isFalse,
      );
      expect(
        const AppState(authStatus: AppAuthStatus.login).isLoggedIn,
        isFalse,
      );
      expect(
        const AppState(authStatus: AppAuthStatus.register).isLoggedIn,
        isFalse,
      );
    });
  });
}
