import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/permissions/constants/permission_consent_copy.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/permissions/widgets/permission_consent_toggle_row.dart';

/// Settings/Attributes-style card listing permissions with default-on toggles.
class PermissionConsentSheet extends ConsumerWidget {
  const PermissionConsentSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consent = ref.watch(permissionConsentNotifierProvider);
    final notifier = ref.read(permissionConsentNotifierProvider.notifier);
    final media = MediaQuery.sizeOf(context);
    final maxSheetHeight = media.height * 0.82;

    return Positioned.fill(
      child: Material(
        color: Colors.black.withValues(alpha: 0.72),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 420,
                maxHeight: maxSheetHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceCardLight,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          PermissionConsentCopy.title,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.title(
                            context,
                            fontSize: 20,
                          ).copyWith(color: AppColors.textPrimaryLight),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          PermissionConsentCopy.subtitle,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.primary(context, fontSize: 14)
                              .copyWith(
                                color: AppColors.textPrimaryLight.withValues(
                                  alpha: 0.8,
                                ),
                                height: 1.45,
                              ),
                        ),
                        const SizedBox(height: 16),
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                for (final kind
                                    in PermissionConsentCopy.sheetPermissions)
                                  PermissionConsentToggleRow(
                                    kind: kind,
                                    isRequired:
                                        PermissionConsentCopy.isRequired(kind),
                                    value:
                                        PermissionConsentCopy.isRequired(
                                          kind,
                                        ) ||
                                        consent.isOptedIn(kind),
                                    onChanged: (next) {
                                      notifier.setDraftPreference(kind, next);
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.textOnPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () {
                              notifier.completeSheet();
                            },
                            child: const Text(
                              PermissionConsentCopy.continueLabel,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
