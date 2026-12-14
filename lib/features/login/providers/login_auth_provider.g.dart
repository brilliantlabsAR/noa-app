// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'login_auth_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// JWT authentication for the login feature.
///
/// Email OTP and OAuth go through [AuthRepository] (JWT session).

@ProviderFor(LoginAuth)
final loginAuthProvider = LoginAuthProvider._();

/// JWT authentication for the login feature.
///
/// Email OTP and OAuth go through [AuthRepository] (JWT session).
final class LoginAuthProvider extends $NotifierProvider<LoginAuth, void> {
  /// JWT authentication for the login feature.
  ///
  /// Email OTP and OAuth go through [AuthRepository] (JWT session).
  LoginAuthProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'loginAuthProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$loginAuthHash();

  @$internal
  @override
  LoginAuth create() => LoginAuth();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$loginAuthHash() => r'11c84c81e0c45f03bd005f7c01e4c92317cd322e';

/// JWT authentication for the login feature.
///
/// Email OTP and OAuth go through [AuthRepository] (JWT session).

abstract class _$LoginAuth extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
