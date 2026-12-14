import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/features/login/providers/login_auth_provider.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/login/theme/login_theme.dart';

/// Simple email entry form that sends OTP and calls back with email.
class EmailEntryForm extends ConsumerStatefulWidget {
  final String? initialEmail;
  final void Function(String email) onOtpSent;
  final VoidCallback onBack;
  final Function(String message, {bool isWarning}) onError;
  final VoidCallback onSignupPressed;
  final VoidCallback onLoginPressed;
  final bool isSignUpMode;

  const EmailEntryForm({
    super.key,
    this.initialEmail,
    required this.onOtpSent,
    required this.onBack,
    required this.onError,
    required this.onSignupPressed,
    required this.onLoginPressed,
    this.isSignUpMode = false,
  });

  @override
  ConsumerState<EmailEntryForm> createState() => _EmailEntryFormState();
}

class _EmailEntryFormState extends ConsumerState<EmailEntryForm> {
  late final TextEditingController _emailController;
  late final FocusNode _focusNode;
  bool _isLoading = false;
  String? _emailError;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEmail ?? '';
    _emailController = TextEditingController(text: initial);
    if (initial.isNotEmpty) {
      _emailController.selection = TextSelection.collapsed(
        offset: initial.length,
      );
    }
    _focusNode = FocusNode();
  }

  @override
  void didUpdateWidget(covariant EmailEntryForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialEmail != oldWidget.initialEmail &&
        widget.initialEmail != null &&
        _emailController.text.isEmpty) {
      _emailController.text = widget.initialEmail!;
      _emailController.selection = TextSelection.collapsed(
        offset: widget.initialEmail!.length,
      );
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  bool _validateEmail(String email) {
    if (email.isEmpty) {
      setState(() => _emailError = "Please enter your email address");
      widget.onError("Please enter your email address", isWarning: true);
      return false;
    }

    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(email)) {
      setState(() => _emailError = "Please enter a valid email address");
      widget.onError("Please enter a valid email address", isWarning: true);
      return false;
    }

    setState(() => _emailError = null);
    return true;
  }

  Future<void> _sendOtp() async {
    final email = _emailController.text.trim();
    if (!_validateEmail(email)) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final connectivityResult = await Connectivity().checkConnectivity();
      final isConnected = connectivityResult.any(
        (r) => r != ConnectivityResult.none,
      );

      if (!isConnected) {
        widget.onError("No internet connection.");
        setState(() => _isLoading = false);
        return;
      }

      // Send OTP via REST API
      final loginAuth = ref.read(loginAuthProvider.notifier);
      await loginAuth.sendEmailOtp(email);
      widget.onOtpSent(email);
    } on AuthException catch (e) {
      widget.onError(e.message);
    } on SocketException catch (_) {
      widget.onError("No internet connection.");
    } catch (e) {
      widget.onError("Failed to send code. Try again.");
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BaseContainerWithHeader(
      title: widget.isSignUpMode ? 'EMAIL SIGN UP' : 'EMAIL LOGIN',
      iconAssetPath: 'assets/icons/email.svg',
      iconColor: Colors.white,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      elevation: BaseContainerElevation.none,
      padding: const EdgeInsets.all(24),
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 8),

            // Email input
            BaseInput(
              controller: _emailController,
              focusNode: _focusNode,
              hintText: 'your@email.com',
              onChanged: (_) {
                if (_emailError != null) {
                  setState(() => _emailError = null);
                }
              },
              keyboardType: TextInputType.emailAddress,
              width: double.infinity,
            ),

            // Email error message
            if (_emailError != null) ...[
              const SizedBox(height: 8),
              Text(_emailError!, style: LoginTheme.errorCaption(context)),
            ],

            const SizedBox(height: 24),

            // Continue button
            BaseButton(
              width: double.infinity,
              height: 50,
              text: _isLoading ? "SENDING..." : "CONTINUE",
              primaryColor: AppColors.primary,
              loading: _isLoading,
              haptics: true,
              onPressed: _isLoading ? null : _sendOtp,
            ),

            const SizedBox(height: 24),

            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.isSignUpMode ? 'Have account? ' : 'No account? ',
                  style: LoginTheme.modeTogglePrompt(context),
                ),
                GestureDetector(
                  onTap: widget.isSignUpMode
                      ? widget.onLoginPressed
                      : widget.onSignupPressed,
                  child: Text(
                    widget.isSignUpMode ? 'LOG IN' : 'SIGN UP',
                    style: LoginTheme.modeToggleAction(context),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Back link
            GestureDetector(
              onTap: widget.onBack,
              child: Text(
                AppTypography.structuralLabel('GO BACK'),
                style: LoginTheme.backLink(context),
              ),
            ),

            const SizedBox(height: 8),
          ],
        ),
      ],
    );
  }
}
