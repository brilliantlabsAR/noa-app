import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/widgets/base_container.dart';

/// Account identity card: name, full email, copy, and optional Verify below.
class UserInfoCard extends StatelessWidget {
  final String displayName;
  final String email;

  /// From profile `emailVerified`. When false, shows Verify under the email.
  final bool emailVerified;

  /// Opens email verification sheet. Ignored when [emailVerified] is true.
  final VoidCallback? onVerifyEmail;

  const UserInfoCard({
    super.key,
    required this.displayName,
    required this.email,
    this.emailVerified = true,
    this.onVerifyEmail,
  });

  void _copyEmail(BuildContext context) {
    if (email.isEmpty || email == 'Not logged in') {
      return;
    }
    Clipboard.setData(ClipboardData(text: email));
    showToast('Email copied to clipboard', context, kind: AppToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    final Color bgColor = AppColors.islandSurface(context);
    const Color borderColor = AppColors.primary;
    final showVerify = !emailVerified && onVerifyEmail != null;
    final nameStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary(context),
      height: 1.35,
    );
    final emailStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: AppColors.textSecondary(context), height: 1.35);

    return BaseContainer(
      variant: BaseContainerVariant.standard,
      elevation: BaseContainerElevation.subtle,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      backgroundColor: bgColor,
      borderColor: borderColor,
      borderWidth: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  border: Border.all(color: AppColors.primary, width: 2),
                ),
                child: Center(
                  child: Image.asset(
                    'assets/icons/profile.png',
                    width: 24,
                    height: 24,
                    cacheWidth: (24 * MediaQuery.devicePixelRatioOf(context))
                        .round(),
                    color: AppColors.primary,
                    colorBlendMode: BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(displayName, style: nameStyle),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(email, softWrap: true, style: emailStyle),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _copyEmail(context),
                          child: const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.copy,
                              size: 16,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showVerify) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: onVerifyEmail,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: AppColors.primary,
                              width: 1.5,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Verify',
                            style:
                                AppTypography.bodySmall(
                                  context,
                                  color: AppColors.primary,
                                ).copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
