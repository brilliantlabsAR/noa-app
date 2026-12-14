import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/profile/providers/email_verification_provider.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/otp_code_fields.dart';

/// Shows the email verification bottom sheet (email → OTP in one sheet).
Future<void> showEmailVerificationSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return const EmailVerificationSheet();
    },
  );
}

/// Bottom sheet shell with email / OTP steps.
class EmailVerificationSheet extends ConsumerWidget {
  const EmailVerificationSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(
      emailVerificationProvider.select((s) => s.sheetStep),
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: step == EmailVerificationSheetStep.email
                  ? const EmailVerificationEmailStep(key: ValueKey('email'))
                  : const EmailVerificationOtpStep(key: ValueKey('otp')),
            ),
          ],
        ),
      ),
    );
  }
}

class EmailVerificationEmailStep extends ConsumerStatefulWidget {
  const EmailVerificationEmailStep({super.key});

  @override
  ConsumerState<EmailVerificationEmailStep> createState() =>
      _EmailVerificationEmailStepState();
}

class _EmailVerificationEmailStepState
    extends ConsumerState<EmailVerificationEmailStep> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: ref.read(emailVerificationProvider).emailDraft,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailVerificationProvider);
    final isRelay = state.isApplePrivateRelay;

    return Column(
      key: const ValueKey('email-step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Verify email', style: SettingsTheme.listTileTitle(context)),
        const SizedBox(height: 6),
        Text(
          isRelay
              ? 'Apple private relay emails cannot be verified. Enter a real email to receive a code.'
              : 'We will send a 6-digit code to confirm this email.',
          style: SettingsTheme.listTileSubtitle(context),
        ),
        const SizedBox(height: 16),
        BaseInput(
          controller: _controller,
          hintText: 'you@example.com',
          labelText: 'Email',
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          errorText: state.actionError,
          onChanged: (v) {
            ref.read(emailVerificationProvider.notifier).setEmailDraft(v);
          },
          onSubmitted: (_) => _send(),
        ),
        const SizedBox(height: 16),
        BaseButton(
          text: state.actionLoading ? 'SENDING...' : 'SEND CODE',
          width: double.infinity,
          loading: state.actionLoading,
          onPressed: state.actionLoading ? null : _send,
        ),
      ],
    );
  }

  Future<void> _send() async {
    final ok = await ref.read(emailVerificationProvider.notifier).sendOtp();
    if (!ok && mounted) {
      final err = ref.read(emailVerificationProvider).actionError;
      if (err != null && err.isNotEmpty) {
        LocalNotification.showError(err);
      }
    }
  }
}

class EmailVerificationOtpStep extends ConsumerStatefulWidget {
  const EmailVerificationOtpStep({super.key});

  @override
  ConsumerState<EmailVerificationOtpStep> createState() =>
      _EmailVerificationOtpStepState();
}

class _EmailVerificationOtpStepState
    extends ConsumerState<EmailVerificationOtpStep> {
  int _resendCooldown = 0;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    setState(() => _resendCooldown = 30);
    Future.doWhile(() async {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) {
        return false;
      }
      if (_resendCooldown <= 1) {
        setState(() => _resendCooldown = 0);
        return false;
      }
      setState(() => _resendCooldown -= 1);
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(emailVerificationProvider);
    final email = state.pendingEmail ?? state.emailDraft;

    return Column(
      key: const ValueKey('otp-step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              onPressed: state.actionLoading
                  ? null
                  : () {
                      ref
                          .read(emailVerificationProvider.notifier)
                          .goToEmailStep();
                    },
              icon: const Icon(Icons.arrow_back),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Text(
                'Enter code',
                style: SettingsTheme.listTileTitle(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Code sent to $email',
          style: SettingsTheme.listTileSubtitle(context),
        ),
        const SizedBox(height: 16),
        OtpCodeFields(
          variant: OtpCodeFieldsVariant.outlined,
          enabled: !state.actionLoading,
          digitStyle: AppTypography.body(
            context,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
          onChanged: (code) {
            ref.read(emailVerificationProvider.notifier).setOtpDraft(code);
          },
          onCompleted: _verify,
        ),
        if (state.actionError != null) ...[
          const SizedBox(height: 8),
          Text(
            state.actionError!,
            style: SettingsTheme.listTileSubtitle(context)
                .copyWith(color: AppColors.accent),
          ),
        ],
        const SizedBox(height: 16),
        BaseButton(
          text: state.actionLoading ? 'VERIFYING...' : 'VERIFY',
          width: double.infinity,
          loading: state.actionLoading,
          onPressed: state.actionLoading ? null : _verify,
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: (_resendCooldown > 0 || state.actionLoading)
              ? null
              : () async {
                  final ok = await ref
                      .read(emailVerificationProvider.notifier)
                      .sendOtp();
                  if (ok && mounted) {
                    _startCooldown();
                    LocalNotification.showInfo('Code resent');
                  }
                },
          child: Text(
            _resendCooldown > 0 ? 'RESEND IN ${_resendCooldown}s' : 'RESEND',
            style: SettingsTheme.captionSmall(context),
          ),
        ),
      ],
    );
  }

  Future<void> _verify() async {
    final result = await ref
        .read(emailVerificationProvider.notifier)
        .verifyOtp();
    if (!mounted) {
      return;
    }
    if (result != null) {
      LocalNotification.showSuccess('Email verified');
      Navigator.of(context).pop();
    }
  }
}
