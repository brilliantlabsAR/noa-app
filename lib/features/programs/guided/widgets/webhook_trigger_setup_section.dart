import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/api_keys_repository.dart';
import 'package:noa/core/api/repositories/program_webhooks_repository.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/models/personal_api_key.dart';
import 'package:noa/features/programs/models/program_webhook.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('WebhookTriggerSetupSection');

/// Guided-editor binding UI for [NodeTypeIds.webhookTrigger].
class WebhookTriggerSetupSection extends ConsumerStatefulWidget {
  const WebhookTriggerSetupSection({
    super.key,
    required this.programId,
    required this.nodeId,
    required this.nodeLabel,
    required this.initialWebhookUrl,
    required this.initialWebhookId,
    required this.onFieldChanged,
  });

  final String programId;
  final String nodeId;
  final String nodeLabel;
  final String initialWebhookUrl;
  final String initialWebhookId;
  final void Function(String field, dynamic value) onFieldChanged;

  @override
  ConsumerState<WebhookTriggerSetupSection> createState() =>
      _WebhookTriggerSetupSectionState();
}

class _WebhookTriggerSetupSectionState
    extends ConsumerState<WebhookTriggerSetupSection> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  ProgramWebhook? _webhook;
  String? _createdSecret;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadExisting());
    });
  }

  Future<void> _loadExisting() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(programWebhooksRepositoryProvider);
      final rows = await repo.listWebhooks(widget.programId);
      ProgramWebhook? match;
      for (final row in rows) {
        if (row.nodeId == widget.nodeId) {
          match = row;
          break;
        }
      }
      if (match == null && widget.initialWebhookId.isNotEmpty) {
        for (final row in rows) {
          if (row.id == widget.initialWebhookId) {
            match = row;
            break;
          }
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _webhook = match;
        _loading = false;
      });
      if (match != null) {
        _syncConfig(match);
      }
    } catch (e, st) {
      _log.warning('Failed to list program webhooks: $e', e, st);
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = GuidedUiStrings.webhookLoadError;
      });
    }
  }

  void _syncConfig(ProgramWebhook webhook) {
    widget.onFieldChanged(NodeFieldKeys.webhookUrl, webhook.webhookUrl);
    widget.onFieldChanged(NodeFieldKeys.webhookId, webhook.id);
    final keyId = webhook.apiKey?.id;
    if (keyId != null && keyId > 0) {
      widget.onFieldChanged(NodeFieldKeys.apiKeyId, keyId);
    }
  }

  Future<void> _createBinding() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final keysRepo = ref.read(apiKeysRepositoryProvider);
      final keys = await keysRepo.listNamedKeys();
      PersonalApiKey? key = keys.isEmpty ? null : keys.first;
      if (key == null) {
        key = await keysRepo.createNamedKey(
          name: GuidedUiStrings.webhookDefaultKeyName,
        );
        _createdSecret = key.apiKey;
      }
      final webhook = await ref
          .read(programWebhooksRepositoryProvider)
          .createWebhook(
            programId: widget.programId,
            name: _webhookName(),
            nodeId: widget.nodeId,
            apiKeyId: key.id,
            enabled: true,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _webhook = webhook;
        _busy = false;
      });
      _syncConfig(webhook);
      LocalNotification.showSuccess(GuidedUiStrings.webhookCreated);
    } catch (e, st) {
      _log.warning('Failed to create webhook: $e', e, st);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = GuidedUiStrings.webhookCreateError;
      });
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    final current = _webhook;
    if (current == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      final updated = await ref
          .read(programWebhooksRepositoryProvider)
          .patchWebhook(
            programId: widget.programId,
            webhookId: current.id,
            enabled: enabled,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _webhook = updated;
        _busy = false;
      });
    } catch (e, st) {
      _log.warning('Failed to patch webhook: $e', e, st);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = GuidedUiStrings.webhookUpdateError;
      });
    }
  }

  String _webhookName() {
    final label = widget.nodeLabel.trim();
    if (label.isEmpty) {
      return GuidedUiStrings.webhookDefaultName;
    }
    return label;
  }

  Future<void> _copy(String value, String successMessage) async {
    await Clipboard.setData(ClipboardData(text: value));
    LocalNotification.showSuccess(successMessage);
  }

  @override
  Widget build(BuildContext context) {
    final url = _webhook?.webhookUrl ?? widget.initialWebhookUrl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            GuidedUiStrings.webhookSectionTitle,
            style: AppTextStyles.emphasis(context, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(
            GuidedUiStrings.webhookSectionBody,
            style: AppTypography.body(
              context,
              fontSize: 12,
            ).copyWith(color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (url.isEmpty)
            FilledButton(
              onPressed: _busy ? null : _createBinding,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                _busy
                    ? GuidedUiStrings.webhookCreating
                    : GuidedUiStrings.webhookCreateAction,
                style: AppTypography.body(
                  context,
                  fontSize: 13,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            )
          else ...[
            _CopyField(
              label: GuidedUiStrings.webhookUrlLabel,
              value: url,
              onCopy: () =>
                  unawaited(_copy(url, GuidedUiStrings.webhookUrlCopied)),
            ),
            if (_webhook != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      GuidedUiStrings.webhookEnabledLabel,
                      style: AppTextStyles.emphasis(context, fontSize: 12),
                    ),
                  ),
                  Switch.adaptive(
                    value: _webhook!.enabled,
                    onChanged: _busy
                        ? null
                        : (value) {
                            unawaited(_setEnabled(value));
                          },
                  ),
                ],
              ),
              if ((_webhook!.lastTriggeredAt ?? '').isNotEmpty)
                Text(
                  '${GuidedUiStrings.webhookLastTriggeredLabel}: '
                  '${_webhook!.lastTriggeredAt}',
                  style: AppTypography.body(
                    context,
                    fontSize: 11,
                  ).copyWith(color: AppColors.textSecondary(context)),
                ),
            ],
          ],
          if ((_createdSecret ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            _CopyField(
              label: GuidedUiStrings.webhookSecretLabel,
              value: _createdSecret!,
              onCopy: () => unawaited(
                _copy(_createdSecret!, GuidedUiStrings.webhookSecretCopied),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              GuidedUiStrings.webhookSecretOnceHint,
              style: AppTypography.body(
                context,
                fontSize: 11,
              ).copyWith(color: ProgramTheme.warning),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: AppTypography.body(
                context,
                fontSize: 12,
              ).copyWith(color: ProgramTheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _CopyField extends StatelessWidget {
  const _CopyField({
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
