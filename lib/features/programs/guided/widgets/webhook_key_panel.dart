import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/models/program_webhook.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Which key a webhook uses, the key text when it was just made, and the
/// action that replaces a lost key.
class WebhookKeyPanel extends StatelessWidget {
  const WebhookKeyPanel({
    super.key,
    required this.apiKey,
    required this.secret,
    required this.busy,
    required this.onCopySecret,
    required this.onMakeNewKey,
  });

  final ProgramWebhookApiKey? apiKey;

  /// Key text, set only right after the key was created.
  final String? secret;
  final bool busy;
  final VoidCallback onCopySecret;
  final VoidCallback onMakeNewKey;

  @override
  Widget build(BuildContext context) {
    final secretText = secret ?? '';
    final hintStyle = AppTypography.body(
      context,
      fontSize: 11,
    ).copyWith(color: AppColors.textSecondary(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (secretText.isNotEmpty) ...[
          WebhookCopyField(
            label: GuidedUiStrings.webhookSecretLabel,
            value: secretText,
            onCopy: onCopySecret,
          ),
          const SizedBox(height: 4),
          Text(
            GuidedUiStrings.webhookSecretOnceHint,
            style: AppTypography.body(
              context,
              fontSize: 11,
            ).copyWith(color: ProgramTheme.warning),
          ),
        ] else if (apiKey != null) ...[
          Text(
            GuidedUiStrings.webhookKeyInUse(apiKey!.name, apiKey!.prefix),
            style: AppTextStyles.emphasis(context, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(GuidedUiStrings.webhookKeySharedHint, style: hintStyle),
        ],
        if (apiKey != null || secretText.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: busy ? null : onMakeNewKey,
              child: Text(
                busy
                    ? GuidedUiStrings.webhookNewKeyBusy
                    : GuidedUiStrings.webhookNewKeyAction,
              ),
            ),
          ),
      ],
    );
  }
}

/// Read-only value with a copy button, used for the webhook URL and key.
class WebhookCopyField extends StatelessWidget {
  const WebhookCopyField({
    super.key,
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.emphasis(context, fontSize: 12)),
        const SizedBox(height: 6),
        Container(
          decoration: BoxDecoration(
            color: ProgramTheme.slateFieldBgLight,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            border: Border.all(color: ProgramTheme.slateFieldBorderLight),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: AppTextStyles.input(
                    context,
                    fontSize: 12,
                  ).copyWith(fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
              ),
              IconButton(
                tooltip: GuidedUiStrings.webhookCopyTooltip,
                icon: Icon(Icons.copy, color: AppColors.textSecondary(context)),
                onPressed: onCopy,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
