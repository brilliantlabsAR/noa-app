import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/email_verification_verify_response.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'email_verification_provider.g.dart';

final _log = Logger('EmailVerification');

enum EmailVerificationSheetStep { email, otp }

/// True for Apple Hide My Email / private relay addresses.
bool isApplePrivateRelayEmail(String email) {
  final lower = email.trim().toLowerCase();
  return lower.endsWith('@privaterelay.appleid.com') ||
      lower.contains('privaterelay.appleid.com');
}

/// Sheet state for request/verify OTP. Visibility is gated by profile
/// `emailVerified` — not by calling the status endpoint.
@Riverpod(keepAlive: false)
class EmailVerification extends _$EmailVerification {
  @override
  EmailVerificationUiState build() {
    return const EmailVerificationUiState();
  }

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  /// Prefill sheet from current profile email (empty for private relay).
  void prepareFromProfile({required String email}) {
    final trimmed = email.trim();
    final relay = isApplePrivateRelayEmail(trimmed);
    state = state.copyWith(
      sheetStep: EmailVerificationSheetStep.email,
      emailDraft: relay ? '' : trimmed,
      otpDraft: '',
      pendingEmail: null,
      actionError: null,
      actionLoading: false,
      isApplePrivateRelay: relay,
    );
  }

  void setEmailDraft(String value) {
    state = state.copyWith(emailDraft: value.trim(), actionError: null);
  }

  void setOtpDraft(String value) {
    state = state.copyWith(otpDraft: value.trim(), actionError: null);
  }

  void goToEmailStep() {
    state = state.copyWith(
      sheetStep: EmailVerificationSheetStep.email,
      actionError: null,
    );
  }

  Future<bool> sendOtp() async {
    final email = state.emailDraft.trim();
    if (email.isEmpty) {
      state = state.copyWith(actionError: 'Please enter your email address');
      return false;
    }
    state = state.copyWith(actionLoading: true, actionError: null);
    try {
      final result = await _auth.requestEmailVerificationOtp(email);
      state = state.copyWith(
        actionLoading: false,
        sheetStep: EmailVerificationSheetStep.otp,
        pendingEmail: result.email.isNotEmpty ? result.email : email,
        otpDraft: '',
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(actionLoading: false, actionError: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(
        actionLoading: false,
        actionError: 'Failed to send verification code.',
      );
      return false;
    }
  }

  Future<EmailVerificationVerifyResponse?> verifyOtp() async {
    final email = (state.pendingEmail ?? state.emailDraft).trim();
    final otp = state.otpDraft.trim();
    if (otp.length != 6) {
      state = state.copyWith(actionError: 'OTP must be 6 digits');
      return null;
    }
    state = state.copyWith(actionLoading: true, actionError: null);
    try {
      final result = await _auth.verifyEmailVerificationOtp(
        email: email,
        otp: otp,
      );
      await _applyVerifiedResult(result);
      state = state.copyWith(
        actionLoading: false,
        sheetStep: EmailVerificationSheetStep.email,
        otpDraft: '',
      );
      return result;
    } on AuthException catch (e) {
      state = state.copyWith(actionLoading: false, actionError: e.message);
      return null;
    } catch (e) {
      state = state.copyWith(
        actionLoading: false,
        actionError: 'Failed to verify email.',
      );
      return null;
    }
  }

  Future<void> _applyVerifiedResult(
    EmailVerificationVerifyResponse result,
  ) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null || userId.isEmpty) {
      return;
    }
    try {
      final detail = await ref.read(profileProvider.notifier).reload();
      await ref
          .read(appStateManagerProvider.notifier)
          .syncUserFromProfile(detail, userId);
    } catch (e) {
      _log.warning('profile reload after verify failed: $e');
      try {
        await ref.read(profileManagerProvider.notifier).updateProfile(userId, {
          'email': result.email,
          'plan': result.plan,
          if (result.planExpiry != null) 'planExpiry': result.planExpiry,
        });
      } catch (e2) {
        _log.warning('profile patch after verify failed: $e2');
      }
    }
  }
}

class EmailVerificationUiState {
  const EmailVerificationUiState({
    this.sheetStep = EmailVerificationSheetStep.email,
    this.emailDraft = '',
    this.otpDraft = '',
    this.pendingEmail,
    this.actionLoading = false,
    this.actionError,
    this.isApplePrivateRelay = false,
  });

  final EmailVerificationSheetStep sheetStep;
  final String emailDraft;
  final String otpDraft;
  final String? pendingEmail;
  final bool actionLoading;
  final String? actionError;
  final bool isApplePrivateRelay;

  EmailVerificationUiState copyWith({
    EmailVerificationSheetStep? sheetStep,
    String? emailDraft,
    String? otpDraft,
    String? pendingEmail,
    bool? actionLoading,
    String? actionError,
    bool? isApplePrivateRelay,
  }) {
    return EmailVerificationUiState(
      sheetStep: sheetStep ?? this.sheetStep,
      emailDraft: emailDraft ?? this.emailDraft,
      otpDraft: otpDraft ?? this.otpDraft,
      pendingEmail: pendingEmail ?? this.pendingEmail,
      actionLoading: actionLoading ?? this.actionLoading,
      actionError: actionError,
      isApplePrivateRelay: isApplePrivateRelay ?? this.isApplePrivateRelay,
    );
  }
}
