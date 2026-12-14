import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/login/theme/login_theme.dart';
import 'package:noa/features/login/providers/login_auth_provider.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/otp_code_fields.dart';

/// Component for OTP verification
/// Handles OTP input, verification, and resending
class OtpVerificationForm extends ConsumerStatefulWidget {
  final String email;
  final Function(AuthResult authResult) onVerified;
  final VoidCallback onBack;
  final Function(String message, {bool isWarning}) onError;
  final VoidCallback onResendOtp;

  const OtpVerificationForm({
    super.key,
    required this.email,
    required this.onVerified,
    required this.onBack,
    required this.onError,
    required this.onResendOtp,
  });

  @override
  ConsumerState<OtpVerificationForm> createState() =>
      _OtpVerificationFormState();
}

class _OtpVerificationFormState extends ConsumerState<OtpVerificationForm> {
  final _log = Logger("OtpVerificationForm");
  String _otpCode = '';
  bool _isVerifying = false;
  bool _isResending = false;
  String? _otpError;
  int _resendCooldown = 0;

  @override
  void initState() {
    super.initState();
    _startResendCooldown();
  }

  /// Start cooldown timer for resend button
  void _startResendCooldown() {
    setState(() {
      _resendCooldown = 30; // 30 seconds cooldown
    });

    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) {
        return false;
      }

      setState(() {
        _resendCooldown--;
      });

      return _resendCooldown > 0;
    });
  }

  /// Validate OTP format
  bool _validateOtp(String otp) {
    if (otp.isEmpty) {
      setState(() {
        _otpError = "Please enter the OTP code";
      });
      widget.onError("Please enter the OTP code", isWarning: true);
      return false;
    }

    if (otp.length != 6) {
      setState(() {
        _otpError = "OTP must be 6 digits";
      });
      widget.onError("OTP must be 6 digits", isWarning: true);
      return false;
    }

    setState(() {
      _otpError = null;
    });
    return true;
  }

  /// Verify the entered OTP via REST API.
  Future<void> _verifyOtp() async {
    final otp = _otpCode.trim();

    if (!_validateOtp(otp)) {
      return;
    }

    setState(() {
      _isVerifying = true;
    });

    try {
      // Check internet connection FIRST using connectivity_plus directly
      final connectivityResult = await Connectivity().checkConnectivity();
      final isConnected = connectivityResult.any(
        (r) => r != ConnectivityResult.none,
      );

      if (!isConnected) {
        widget.onError("No internet connection. Please check your network.");
        return;
      }

      final loginAuth = ref.read(loginAuthProvider.notifier);
      final result = await loginAuth.verifyEmailOtp(
        email: widget.email,
        otp: otp,
      );

      // Success — pass the full auth result to the parent
      widget.onVerified(result);
    } on AuthException catch (e) {
      // Field-level validation or auth errors from REST API
      setState(() {
        _otpError = e.message;
      });
      widget.onError(e.message);
    } on SocketException catch (_) {
      widget.onError("No internet connection. Please check your network.");
    } on TimeoutException catch (_) {
      widget.onError("Request timed out. Please try again.");
    } catch (e) {
      _log.warning("OTP verification failed: $e");
      widget.onError("Verification failed. Please try again.");
    } finally {
      if (mounted) {
        setState(() {
          _isVerifying = false;
        });
      }
    }
  }

  /// Resend OTP to the email via REST API.
  Future<void> _resendOtp() async {
    if (_resendCooldown > 0 || _isResending) {
      return;
    }

    setState(() {
      _isResending = true;
    });

    try {
      // Check internet access first
      final connectivityResult = await Connectivity().checkConnectivity();
      final isConnected = connectivityResult.any(
        (r) => r != ConnectivityResult.none,
      );

      if (!isConnected) {
        widget.onError("No internet connection.");
        setState(() => _isResending = false);
        return;
      }

      // Resend OTP via REST API
      final loginAuth = ref.read(loginAuthProvider.notifier);
      await loginAuth.sendEmailOtp(widget.email);
      _log.info("Resent OTP to ${LogPayloadSanitizer.maskEmail(widget.email)}");

      // Success
      widget.onResendOtp();
      _startResendCooldown();
    } on AuthException catch (e) {
      widget.onError(e.message);
    } catch (e) {
      _log.warning("Failed to resend OTP: $e");
      widget.onError("Failed to resend code. Please try again.");
    } finally {
      if (mounted) {
        setState(() {
          _isResending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          AppTypography.structuralLabel('ENTER CODE'),
          style: LoginTheme.pageTitle(context),
        ),
        const SizedBox(height: 8),
        Text(
          widget.email,
          style: LoginTheme.pageSubtitle(context)
              .copyWith(color: AppColors.primary),
        ),
        const SizedBox(height: 40),
        OtpCodeFields(
          enabled: !_isVerifying,
          digitStyle: LoginTheme.otpDigit(context)
              .copyWith(fontSize: 20, color: AppColors.textPrimary(context)),
          onChanged: (code) {
            _otpCode = code;
            if (_otpError != null) {
              setState(() {
                _otpError = null;
              });
            }
          },
          onCompleted: _verifyOtp,
        ),
        if (_otpError != null) ...[
          const SizedBox(height: 8),
          Text(
            _otpError!,
            style: LoginTheme.errorCaption(context),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 30),
        BaseButton(
          width: 200,
          height: 50,
          text: _isVerifying ? "CHECKING..." : "VERIFY",
          primaryColor: AppColors.primary,
          loading: _isVerifying,
          haptics: true,
          onPressed: _isVerifying ? null : () => _verifyOtp(),
        ),
        const SizedBox(height: 20),
        TextButton(
          onPressed: (_resendCooldown > 0 || _isResending) ? null : _resendOtp,
          child: Text(
            _resendCooldown > 0
                ? "WAIT ${_resendCooldown}s"
                : (_isResending ? "SENDING..." : "RESEND"),
            style: LoginTheme.modeToggleAction(context).copyWith(
              color: (_resendCooldown > 0 || _isResending)
                  ? AppColors.textSecondary(context)
                  : AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        GestureDetector(
          onTap: widget.onBack,
          child: Text(
            AppTypography.structuralLabel('GO BACK'),
            style: LoginTheme.backLink(context),
          ),
        ),
      ],
    );
  }
}
