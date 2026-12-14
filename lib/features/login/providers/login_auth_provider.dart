import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';
import 'package:noa/features/notifications/services/push_token_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

part 'login_auth_provider.g.dart';

/// JWT authentication for the login feature.
///
/// Email OTP and OAuth go through [AuthRepository] (JWT session).
@Riverpod(keepAlive: true)
class LoginAuth extends _$LoginAuth {
  static final _log = Logger('LoginAuth');
  @override
  void build() {}

  Future<void> sendEmailOtp(String email, {String? name}) async {
    await _signOutGoogleCachedCredentials();
    final authRepo = ref.read(authRepositoryProvider);
    await authRepo.sendEmailOtp(email, name: name);
    _log.info('OTP sent to ${LogPayloadSanitizer.maskEmail(email)}');
  }

  Future<AuthResult> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    await _signOutGoogleCachedCredentials();
    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.verifyEmailOtp(email: email, otp: otp);
    _afterSuccessfulLogin(result);
    return result;
  }

  Future<AuthResult> loginWithGoogle() async {
    await _signOutGoogleCachedCredentials();

    final signIn = GoogleSignIn.instance;
    await signIn.initialize(
      clientId: NoaEnvConstants.googleiOSClientId,
      serverClientId: NoaEnvConstants.googleServerClientId,
    );

    final googleAccount = await signIn.authenticate();
    final idToken = googleAccount.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('No ID token from Google');
    }

    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.loginWithGoogle(idToken: idToken);
    _log.info('Google login successful');
    _afterSuccessfulLogin(result);
    return result;
  }

  Future<AuthResult> loginWithApple() async {
    await _signOutGoogleCachedCredentials();

    final credential = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );

    final idToken = credential.identityToken;
    if (idToken == null) {
      throw const AuthException('No ID token from Apple');
    }

    String? name;
    if (credential.givenName != null) {
      name = credential.givenName!;
      if (credential.familyName != null) {
        name = '$name ${credential.familyName}';
      }
    }

    final authRepo = ref.read(authRepositoryProvider);
    final result = await authRepo.loginWithApple(idToken: idToken, name: name);
    _log.info('Apple login successful');
    _afterSuccessfulLogin(result);
    return result;
  }

  void _afterSuccessfulLogin(AuthResult result) {
    _registerPushTokens();
  }

  void _registerPushTokens() {
    try {
      // Single path: sync any token cached before JWT was available.
      // Post-login OS permission sweep may call [FcmService.synchronizeOsNotificationAuthAndToken].
      ref.read(pushTokenServiceProvider.notifier).syncPendingToken();
    } catch (e) {
      _log.warning('Failed to register push tokens: $e');
    }
  }

  Future<void> _signOutGoogleCachedCredentials() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }
    try {
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      _log.fine('Google sign-out before login (non-critical): $e');
    }
  }
}
