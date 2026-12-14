import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';
import 'package:noa/features/ai_models/providers/on_device_model_issues_provider.dart';
import 'package:noa/widgets/ai_model_reload_button.dart';
import 'package:noa/core/utils/storage_space.dart';

/// Shown in Settings when any on-device model is in [ModelPhase.error].
///
/// Per-issue Retry + Reload all when 2+ failed (aligned with connect checklist).
class SettingsAiModelsStatusBanner extends ConsumerStatefulWidget {
  const SettingsAiModelsStatusBanner({super.key});

  @override
  ConsumerState<SettingsAiModelsStatusBanner> createState() =>
      _SettingsAiModelsStatusBannerState();
}

class _SettingsAiModelsStatusBannerState
    extends ConsumerState<SettingsAiModelsStatusBanner> {
  bool _isReloadingAll = false;
  ModelId? _retryingId;

  Future<void> _reloadAll() async {
    if (_isReloadingAll || _retryingId != null) {
      return;
    }
    setState(() {
      _isReloadingAll = true;
    });

    try {
      await ref
          .read(modelPrefetchCoordinatorProvider)
          .retryFailedModelsFromUser();
    } catch (_) {
      // Errors are reflected in registry state.
    } finally {
      if (mounted) {
        setState(() {
          _isReloadingAll = false;
        });
      }
    }
  }

  Future<void> _retryOne(ModelId id) async {
    if (_isReloadingAll || _retryingId != null) {
      return;
    }
    setState(() {
      _retryingId = id;
    });
    try {
      await ref.read(modelPrefetchCoordinatorProvider).retryModelFromUser(id);
    } catch (_) {
      // Errors stay in registry.
    } finally {
      if (mounted) {
        setState(() {
          _retryingId = null;
        });
      }
    }
  }

  Future<void> _copyIssues(List<OnDeviceModelIssue> issues) async {
    await Clipboard.setData(
      ClipboardData(text: onDeviceModelIssuesCopyText(issues)),
    );
    if (!mounted) {
      return;
    }
    showToast('Issue details copied', context, kind: AppToastKind.success);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(hasOnDeviceModelIssuesProvider)) {
      return const SizedBox.shrink();
    }

    final issues = ref.watch(onDeviceModelIssuesProvider);
    final headline = onDeviceModelIssuesHeadline(issues);
    final advice = onDeviceModelIssuesAdvice(
      issues,
      phoneMode: ref.watch(glasslessModeNotifierProvider),
    );
    final busy = _isReloadingAll || _retryingId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 20,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      headline,
                      style: AppTypography.body(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy technical details',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    onPressed: () => _copyIssues(issues),
                    icon: Icon(
                      Icons.copy_rounded,
                      size: 18,
                      color: AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ),
              if (issues.length >= 2) ...[
                const SizedBox(height: 10),
                AiModelReloadButton(
                  busy: _isReloadingAll,
                  onPressed: busy && !_isReloadingAll ? null : _reloadAll,
                ),
              ],
              const SizedBox(height: 8),
              for (final issue in issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _IssueRow(
                    issue: issue,
                    retryBusy: _retryingId == issue.id,
                    onRetry: busy ? null : () => _retryOne(issue.id),
                  ),
                ),
              if (advice != null)
                Text(
                  advice,
                  style: AppTypography.caption(context).copyWith(
                    color: AppColors.textSecondary(context),
                    height: 1.35,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _IssueRow extends StatelessWidget {
  const _IssueRow({
    required this.issue,
    required this.retryBusy,
    required this.onRetry,
  });

  final OnDeviceModelIssue issue;
  final bool retryBusy;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            Icons.circle,
            size: 6,
            color: AppColors.accent.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                issue.label,
                style: AppTypography.body(
                  context,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                issue.userMessage,
                style: AppTypography.caption(context).copyWith(
                  color: AppColors.textSecondary(context),
                  height: 1.35,
                ),
              ),
              // Android can open its own "free up space" screen; iOS has no
              // public link, so its message says where to go instead.
              if (issue.kind == OnDeviceModelIssueKind.storage &&
                  StorageSpace.canOpenManageStorage)
                TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 40),
                    alignment: Alignment.centerLeft,
                    foregroundColor: AppColors.primary,
                  ),
                  onPressed: () async {
                    // Android asks the user to free the shortfall.
                    final free = await StorageSpace.freeBytes();
                    final needed = issue.storageNeededBytes;
                    await StorageSpace.openManageStorage(
                      free == null || free >= needed ? needed : needed - free,
                    );
                  },
                  child: Text(
                    'Free up space',
                    style: AppTypography.caption(context).copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Retry',
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          onPressed: retryBusy ? null : onRetry,
          icon: retryBusy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.refresh_rounded,
                  size: 20,
                  color: Theme.of(context).colorScheme.error,
                ),
        ),
      ],
    );
  }
}
