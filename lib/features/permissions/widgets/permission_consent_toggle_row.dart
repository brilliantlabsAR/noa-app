import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/permissions/constants/permission_consent_copy.dart';
import 'package:noa/features/permissions/models/app_permission_kind.dart';

class PermissionConsentToggleRow extends StatelessWidget {
  const PermissionConsentToggleRow({
    required this.kind,
    required this.value,
    required this.onChanged,
    this.isRequired = false,
    super.key,
  });

  final AppPermissionKind kind;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Mandatory permissions show a "Required" pill instead of a toggle.
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  PermissionConsentCopy.labelFor(kind),
                  style: AppTextStyles.primary(context, fontSize: 15).copyWith(
                    color: AppColors.textPrimaryLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  PermissionConsentCopy.whyFor(kind),
                  style: AppTextStyles.secondary(context, fontSize: 13)
                      .copyWith(
                        color: AppColors.textPrimaryLight.withValues(
                          alpha: 0.75,
                        ),
                        height: 1.35,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isRequired)
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                PermissionConsentCopy.requiredLabel,
                style: AppTextStyles.secondary(context, fontSize: 12).copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            )
          else
            Switch.adaptive(
              value: value,
              activeTrackColor: AppColors.primary,
              onChanged: onChanged,
            ),
        ],
      ),
    );
  }
}
