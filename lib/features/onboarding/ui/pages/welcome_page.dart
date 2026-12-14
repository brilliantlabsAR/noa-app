import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/login/providers/login_entry_mode_provider.dart';
import 'package:noa/features/onboarding/constants/welcome_intro_copy.dart';
import 'package:noa/features/onboarding/providers/welcome_intro_provider.dart';
import 'package:noa/features/onboarding/widgets/welcome_pillar.dart';

/// First screen on a fresh install: what Noa is, in three words.
///
/// Shown once per install, before cloud consent and login (it is static and
/// sends nothing anywhere). The pillars appear one by one so each is read.
class WelcomePage extends ConsumerStatefulWidget {
  const WelcomePage({super.key});

  @override
  ConsumerState<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends ConsumerState<WelcomePage> {
  /// Gap between pillars appearing.
  static const _pillarStagger = Duration(milliseconds: 600);
  static const _firstPillarDelay = Duration(milliseconds: 350);

  /// Widest the content gets on tablets / large phones.
  static const double _maxContentWidth = 440;
  static const double _sidePadding = 28;
  static const double _verticalPadding = 24;

  bool _leaving = false;

  Future<void> _continue({required bool signUp}) async {
    if (_leaving) {
      return;
    }
    _leaving = true;
    ref.read(loginOpensInSignUpProvider.notifier).set(signUp);
    await ref.read(welcomeIntroSeenProvider.notifier).markSeen();
    if (!mounted) {
      return;
    }
    // The router sends this on to consent (or login once consent is given).
    context.go(RouteConstants.cloudAiConsent);
  }

  Duration _pillarDelay(int index) =>
      _firstPillarDelay + _pillarStagger * index;

  @override
  Widget build(BuildContext context) {
    final pillars = [
      const WelcomePillar(
        title: WelcomeIntroCopy.askTitle,
        body: WelcomeIntroCopy.askBody,
        accent: AppColors.success,
      ),
      const WelcomePillar(
        title: WelcomeIntroCopy.makeTitle,
        body: WelcomeIntroCopy.makeBody,
        accent: AppColors.tertiary,
      ),
      const WelcomePillar(
        title: WelcomeIntroCopy.playTitle,
        body: WelcomeIntroCopy.playBody,
        accent: AppColors.iconPink,
      ),
    ];
    final ctaDelay = _pillarDelay(pillars.length);

    return Scaffold(
      backgroundColor: AppColors.surfaceDark,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Centre a max-width column on wide screens with side padding
            // (not a Center, which would loosen the min height below).
            final sidePadding = math.max(
              _sidePadding,
              (constraints.maxWidth - _maxContentWidth) / 2,
            );
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: sidePadding,
                vertical: _verticalPadding,
              ),
              child: ConstrainedBox(
                // Short screens scroll; tall ones keep the buttons at the
                // bottom with the pillars above.
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - _verticalPadding * 2,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      _Brand().retroFadeIn(),
                      const SizedBox(height: 36),
                      for (var i = 0; i < pillars.length; i++) ...[
                        pillars[i].retroFadeIn(delay: _pillarDelay(i)),
                        if (i < pillars.length - 1) const SizedBox(height: 26),
                      ],
                      const Spacer(),
                      const SizedBox(height: 36),
                      _Actions(
                        onGetStarted: () => _continue(signUp: true),
                        onHaveAccount: () => _continue(signUp: false),
                      ).retroFadeIn(delay: ctaDelay),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  static const double _logoWidth = 132;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset(
          HeaderBrandConstants.noaFilled,
          width: _logoWidth,
          filterQuality: FilterQuality.none,
          semanticLabel: 'Noa',
        ),
        const SizedBox(height: 12),
        Text(
          WelcomeIntroCopy.tagline,
          style: AppTypography.bodySmall(
            context,
            color: AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.onGetStarted, required this.onHaveAccount});

  final VoidCallback onGetStarted;
  final VoidCallback onHaveAccount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.textPrimaryDark,
              foregroundColor: AppColors.surfaceDark,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: onGetStarted,
            child: Text(
              WelcomeIntroCopy.getStarted,
              style: AppTypography.body(
                context,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.surfaceDark,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: onHaveAccount,
          child: Text(
            WelcomeIntroCopy.haveAccount,
            style: AppTypography.bodySmall(
              context,
              color: AppColors.textSecondaryLight,
            ),
          ),
        ),
      ],
    );
  }
}
