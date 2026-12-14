import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/constants/cloud_ai_consent_copy.dart';
import 'package:noa/core/constants/legal_urls.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/cloud_ai_consent/providers/cloud_ai_consent_provider.dart';
import 'package:noa/widgets/cloud_ai_consent_sections.dart';
import 'package:noa/widgets/global/app_background.dart';
import 'package:noa/widgets/noa_logo_header.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pre-login data-sharing consent (App Review 5.1.1 / 5.1.2). Same canvas as
/// the login page; the router keeps every route here until consent is given.
class CloudAiConsentPage extends ConsumerStatefulWidget {
  const CloudAiConsentPage({super.key});

  @override
  ConsumerState<CloudAiConsentPage> createState() => _CloudAiConsentPageState();
}

class _CloudAiConsentPageState extends ConsumerState<CloudAiConsentPage> {
  bool _declined = false;
  bool _busy = false;

  Future<void> _allow() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    await ref.read(cloudAiConsentProvider.notifier).accept();
    if (!mounted) {
      return;
    }
    final loggedIn = ref.read(appStateManagerProvider).isLoggedIn;
    context.go(loggedIn ? RouteConstants.home : RouteConstants.login);
  }

  Future<void> _notNow() async {
    // A restored session without consent: nothing may reach the cloud, so
    // the only honest outcome is sign-out. Before login there is nothing to
    // leave — the note explains why sign-in waits.
    if (ref.read(appStateManagerProvider).isLoggedIn) {
      await ref.read(appStateManagerProvider.notifier).logout();
      return;
    }
    setState(() => _declined = true);
  }

  Future<void> _openPolicy() async {
    final uri = Uri.parse(LegalUrls.privacyPolicy);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = Colors.black.withValues(alpha: 0.87);
    final media = MediaQuery.of(context);

    return Scaffold(
      backgroundColor: AppBackground.baseColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AppBackground(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 16),
              child: ConstrainedBox(
                // Clamp: a 0×0 first frame or split screen would go negative.
                constraints: BoxConstraints(
                  minHeight: math.max(
                    0.0,
                    media.size.height -
                        media.padding.top -
                        media.padding.bottom -
                        32,
                  ),
                ),
                // No IntrinsicHeight / Spacer: the expandable lists animate
                // their height, which overflows an intrinsic-height column.
                // The min-height box centres a short page; a long one scrolls.
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const NoaLogoHeader(
                      logoWidth: 140,
                      spacing: 0,
                      showText: false,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      CloudAiConsentCopy.title,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.title(
                        context,
                        fontSize: 22,
                      ).copyWith(color: textColor),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      CloudAiConsentCopy.intro,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.primary(
                        context,
                        fontSize: 14,
                      ).copyWith(color: textColor, height: 1.5),
                    ),
                    const SizedBox(height: 22),
                    CloudAiConsentSections(textColor: textColor),
                    RichText(
                      textAlign: TextAlign.center,
                      text: TextSpan(
                        text: CloudAiConsentCopy.privacyPolicyLink,
                        style: AppTypography.bodySmall(context).copyWith(
                          color: AppColors.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.primary,
                        ),
                        recognizer: TapGestureRecognizer()..onTap = _openPolicy,
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.textOnPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        onPressed: _busy ? null : _allow,
                        child: const Text(CloudAiConsentCopy.allowLabel),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed: _busy ? null : _notNow,
                      child: Text(
                        CloudAiConsentCopy.notNowLabel,
                        style: AppTypography.bodySmall(context)
                            .copyWith(color: textColor, fontSize: 13),
                      ),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      child: _declined
                          ? Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                CloudAiConsentCopy.notNowNote,
                                textAlign: TextAlign.center,
                                style: AppTypography.bodySmall(context)
                                    .copyWith(
                                      color: textColor.withValues(alpha: 0.7),
                                      fontSize: 12,
                                      height: 1.4,
                                    ),
                              ),
                            )
                          : const SizedBox(width: double.infinity),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
