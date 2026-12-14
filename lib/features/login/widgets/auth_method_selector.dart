import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/login/theme/login_theme.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/core/utils/app_icons.dart';
import 'package:noa/features/login/providers/login_auth_provider.dart';
import 'package:noa/features/login/widgets/legal_checkbox.dart';
import 'package:noa/widgets/components/base_button.dart';

/// Component that displays authentication method selection buttons.
///
/// Handles Apple, Google, and Email authentication options.
/// Supports a Login / Sign Up mode toggle on the same screen — the
/// underlying API behaviour is identical (OTP / OAuth auto-create).
class AuthMethodSelector extends ConsumerStatefulWidget {
  final void Function(AuthResult authResult) onAppleSignIn;
  final void Function(AuthResult authResult) onGoogleSignIn;
  final VoidCallback onEmailSelected;
  final Function(String message, {bool isWarning}) onError;
  final bool hasAcceptedTerms;
  final ValueChanged<bool> onTermsChanged;

  /// Whether the selector is currently in "Sign Up" mode.
  final bool isSignUpMode;

  /// Called when the user taps the Login ↔ Sign Up toggle link.
  final VoidCallback onModeToggle;

  const AuthMethodSelector({
    super.key,
    required this.onAppleSignIn,
    required this.onGoogleSignIn,
    required this.onEmailSelected,
    required this.onError,
    required this.hasAcceptedTerms,
    required this.onTermsChanged,
    required this.isSignUpMode,
    required this.onModeToggle,
  });

  @override
  ConsumerState<AuthMethodSelector> createState() => _AuthMethodSelectorState();
}

class _AuthMethodSelectorState extends ConsumerState<AuthMethodSelector> {
  bool _isLoading = false;

  /// Create a standardized auth button with retro styling
  Widget _buildAuthButton({
    required BuildContext context,
    required String label,
    required VoidCallback onPressed,
    Widget? icon,
  }) {
    final isEnabled = !_isLoading && widget.hasAcceptedTerms;
    return Opacity(
      opacity: isEnabled ? 1.0 : 0.5,
      child: BaseButton(
        width: 266,
        height: 70,
        text: label,
        primaryColor: AppColors.primary,
        haptics: true,
        onPressed: isEnabled ? onPressed : null,
        icon: icon,
      ),
    );
  }

  /// Handle social authentication (Apple/Google)
  Future<void> _handleSocialAuth(
    BuildContext context,
    Future<AuthResult> Function() signInMethod,
    void Function(AuthResult authResult) onSuccess,
    String provider,
  ) async {
    setState(() => _isLoading = true);
    try {
      // Check internet connection directly to avoid race conditions with cleanup
      final connectivityResult = await Connectivity().checkConnectivity();
      final isConnected = connectivityResult.any(
        (r) => r != ConnectivityResult.none,
      );

      if (!isConnected) {
        widget.onError("No internet connection.");
        return;
      }

      final authResult = await signInMethod();
      onSuccess(authResult);
    } on SocketException catch (_) {
      widget.onError("No internet connection. Please check your network.");
    } catch (e) {
      widget.onError("Unexpected error during $provider sign in: $e");
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Label prefix based on mode.
  String get _verb => widget.isSignUpMode ? 'Sign up with' : 'Sign in with';

  @override
  Widget build(BuildContext context) {
    final loginAuth = ref.watch(loginAuthProvider.notifier);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Apple Sign In (iOS only)
        if (Platform.isIOS) ...[
          _buildAuthButton(
            context: context,
            label: '$_verb Apple',
            icon: AppIcons.icon(
              AppIcons.apple,
              color: AppColors.textPrimaryLight,
            ),
            onPressed: () => _handleSocialAuth(
              context,
              loginAuth.loginWithApple,
              widget.onAppleSignIn,
              "Apple",
            ),
          ).retro(
            RetroAnimationStyle.digitalGlitch,
            delay: 100.ms,
            duration: 600.ms,
          ),
          const SizedBox(height: 18),
        ],

        // Google Sign In
        _buildAuthButton(
          context: context,
          label: '$_verb Google',
          icon: AppIcons.icon(
            AppIcons.google,
            color: AppColors.textPrimaryLight,
          ),
          onPressed: () => _handleSocialAuth(
            context,
            loginAuth.loginWithGoogle,
            widget.onGoogleSignIn,
            "Google",
          ),
        ).retro(
          RetroAnimationStyle.digitalGlitch,
          delay: Platform.isIOS ? 250.ms : 100.ms,
          duration: 600.ms,
        ),
        const SizedBox(height: 18),

        // Email Sign In
        _buildAuthButton(
          context: context,
          label: '$_verb Email',
          icon: AppIcons.pixelIcon(
            AppIcons.email,
            color: AppColors.textPrimaryLight,
          ),
          onPressed: widget.onEmailSelected,
        ).retro(
          RetroAnimationStyle.digitalGlitch,
          delay: Platform.isIOS ? 400.ms : 250.ms,
          duration: 600.ms,
        ),
        const SizedBox(height: 24),
        // Legal disclaimer checkbox
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: LegalCheckbox(
            accepted: widget.hasAcceptedTerms,
            onChanged: widget.onTermsChanged,
          ),
        ).retro(
          RetroAnimationStyle.pixelDissolve,
          delay: 50.ms,
          duration: 400.ms,
        ),

        const SizedBox(height: 40),

        // Login ↔ Sign Up toggle
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              widget.isSignUpMode ? "Have account? " : "No account? ",
              style: LoginTheme.modeTogglePrompt(context),
            ),
            GestureDetector(
              onTap: widget.onModeToggle,
              child: Text(
                widget.isSignUpMode ? "LOG IN" : "SIGN UP",
                style: LoginTheme.modeToggleAction(context),
              ),
            ),
          ],
        ).retro(
          RetroAnimationStyle.pixelDissolve,
          delay: Platform.isIOS ? 650.ms : 500.ms,
          duration: 400.ms,
        ),
      ],
    );
  }
}
