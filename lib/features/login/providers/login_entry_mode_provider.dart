import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which mode the login page opens in, set by the welcome screen.
///
/// "Get started" sets true (new account → sign-up), "I already have an
/// account" sets false (sign-in). Null keeps the login page's own default.
/// The login page reads it once when it opens.
final loginOpensInSignUpProvider = NotifierProvider<LoginOpensInSignUp, bool?>(
  LoginOpensInSignUp.new,
);

class LoginOpensInSignUp extends Notifier<bool?> {
  @override
  bool? build() => null;

  void set(bool signUp) {
    state = signUp;
  }

  /// Read once: a later sign-out lands on the page's own default again.
  void clear() {
    state = null;
  }
}
