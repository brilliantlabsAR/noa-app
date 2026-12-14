// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'email_verification_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Sheet state for request/verify OTP. Visibility is gated by profile
/// `emailVerified` — not by calling the status endpoint.

@ProviderFor(EmailVerification)
final emailVerificationProvider = EmailVerificationProvider._();

/// Sheet state for request/verify OTP. Visibility is gated by profile
/// `emailVerified` — not by calling the status endpoint.
final class EmailVerificationProvider
    extends $NotifierProvider<EmailVerification, EmailVerificationUiState> {
  /// Sheet state for request/verify OTP. Visibility is gated by profile
  /// `emailVerified` — not by calling the status endpoint.
  EmailVerificationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'emailVerificationProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$emailVerificationHash();

  @$internal
  @override
  EmailVerification create() => EmailVerification();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EmailVerificationUiState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EmailVerificationUiState>(value),
    );
  }
}

String _$emailVerificationHash() => r'1488daf916cd9de149f4e2f647c2467f4ebd56f1';

/// Sheet state for request/verify OTP. Visibility is gated by profile
/// `emailVerified` — not by calling the status endpoint.

abstract class _$EmailVerification extends $Notifier<EmailVerificationUiState> {
  EmailVerificationUiState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<EmailVerificationUiState, EmailVerificationUiState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<EmailVerificationUiState, EmailVerificationUiState>,
              EmailVerificationUiState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
