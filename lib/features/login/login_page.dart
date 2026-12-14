import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/auth_exceptions.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/login/providers/login_entry_mode_provider.dart';
import 'package:noa/features/login/widgets/auth_method_selector.dart';
import 'package:noa/features/login/widgets/email_login_form.dart';
import 'package:noa/features/login/widgets/otp_verification_form.dart';
import 'package:noa/widgets/global/app_background.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/noa_logo_header.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Enum representing the different states of the login form
enum LoginFormState { selectMethod, emailEntry, otpVerify }

/// Unified login form — JWT auth for email OTP, Google, and Apple.
class LoginForm extends ConsumerStatefulWidget {
  const LoginForm({super.key});

  @override
  ConsumerState<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends ConsumerState<LoginForm>
    with SingleTickerProviderStateMixin {
  LoginFormState _currentState = LoginFormState.selectMethod;

  String? _pendingEmail;
  bool _hasAcceptedTerms = false;
  bool _isSignUpMode = false;

  late AnimationController _transitionController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    // The welcome screen's "Get started" opens sign-up, "I already have an
    // account" opens sign-in. Without it the page keeps its own default.
    final opensInSignUp = ref.read(loginOpensInSignUpProvider);
    if (opensInSignUp != null) {
      _isSignUpMode = opensInSignUp;
      // Not during build: providers must not change while widgets build.
      Future.microtask(() {
        if (mounted) {
          ref.read(loginOpensInSignUpProvider.notifier).clear();
        }
      });
    }

    _transitionController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _transitionController, curve: Curves.easeInOut),
    );

    _transitionController.forward();
  }

  @override
  void dispose() {
    _transitionController.dispose();
    super.dispose();
  }

  void _transitionToState(LoginFormState newState) async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      if (_transitionController.isAnimating) {
        _transitionController.stop();
      }
      await _transitionController.reverse();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _currentState = newState;
    });
    try {
      await _transitionController.forward();
    } catch (_) {}
  }

  void _handleAuthSuccess({required AuthResult authResult}) async {
    try {
      await ref
          .read(appStateManagerProvider.notifier)
          .login(authResult: authResult);
    } on UserBlockedException catch (e) {
      if (mounted) {
        LocalNotification.showError(
          e.toString(),
          duration: const Duration(seconds: 6),
        );
      }
    } on AuthException catch (e) {
      if (mounted) {
        LocalNotification.showError(e.message);
      }
    } catch (e) {
      if (mounted) {
        LocalNotification.showError('Login failed: $e');
      }
    }
  }

  void _handleAuthError(String message, {bool isWarning = false}) {
    if (!mounted) {
      return;
    }

    if (isWarning) {
      LocalNotification.showWarning(message);
    } else {
      LocalNotification.showError(message);
    }
  }

  void _handleBack() {
    FocusScope.of(context).unfocus();
    switch (_currentState) {
      case LoginFormState.selectMethod:
        break;
      case LoginFormState.emailEntry:
        _transitionToState(LoginFormState.selectMethod);
        break;
      case LoginFormState.otpVerify:
        _transitionToState(LoginFormState.emailEntry);
        break;
    }
  }

  void _handleOtpSent(String email) {
    _pendingEmail = email;
    _transitionToState(LoginFormState.otpVerify);
  }

  void _openEmailFlow({required bool signUpMode}) {
    setState(() {
      _isSignUpMode = signUpMode;
    });
    _transitionToState(LoginFormState.emailEntry);
  }

  Widget _buildContent() {
    switch (_currentState) {
      case LoginFormState.selectMethod:
        return AuthMethodSelector(
          onAppleSignIn: (authResult) {
            _handleAuthSuccess(authResult: authResult);
          },
          onGoogleSignIn: (authResult) {
            _handleAuthSuccess(authResult: authResult);
          },
          onEmailSelected: () {
            _openEmailFlow(signUpMode: _isSignUpMode);
          },
          onError: _handleAuthError,
          hasAcceptedTerms: _hasAcceptedTerms,
          onTermsChanged: (accepted) {
            setState(() {
              _hasAcceptedTerms = accepted;
            });
          },
          isSignUpMode: _isSignUpMode,
          onModeToggle: () {
            setState(() {
              _isSignUpMode = !_isSignUpMode;
            });
          },
        );

      case LoginFormState.emailEntry:
        return EmailEntryForm(
          initialEmail: _pendingEmail,
          onOtpSent: _handleOtpSent,
          onBack: _handleBack,
          onError: _handleAuthError,
          isSignUpMode: _isSignUpMode,
          onSignupPressed: () {
            setState(() {
              _isSignUpMode = true;
            });
          },
          onLoginPressed: () {
            setState(() {
              _isSignUpMode = false;
            });
          },
        );

      case LoginFormState.otpVerify:
        return OtpVerificationForm(
          email: _pendingEmail ?? '',
          onVerified: (authResult) {
            _handleAuthSuccess(authResult: authResult);
          },
          onBack: _handleBack,
          onError: _handleAuthError,
          onResendOtp: () {
            LocalNotification.showSuccess('Code resent to $_pendingEmail');
          },
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = ref.watch(appStateManagerProvider);
    final isAuthLoading = appState.isAuthLoading;

    return Scaffold(
      backgroundColor: AppBackground.baseColor,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AppBackground(),
          SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 30.0),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight:
                        MediaQuery.sizeOf(context).height -
                        MediaQuery.paddingOf(context).top -
                        MediaQuery.paddingOf(context).bottom -
                        MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const SizedBox(width: double.infinity),
                        const Spacer(flex: 2),
                        const NoaLogoHeader(
                          logoWidth: 240,
                          spacing: 0,
                          showText: false,
                        ),
                        const SizedBox(height: 50),
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: _buildContent(),
                        ),
                        const Spacer(flex: 3),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (isAuthLoading)
            Container(
              color: AppColors.textColorGrey,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const NoaLogoHeader(
                      logoWidth: 160,
                      spacing: 0,
                      showText: false,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: 180,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: const LinearProgressIndicator(
                          minHeight: 4,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFF4eaef9),
                          ),
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
