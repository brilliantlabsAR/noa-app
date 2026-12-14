import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';
import 'package:noa/features/programs/services/programs_publish_service.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Modal dialog for publishing or unpublishing programs to the store.
class ProgramPublishModal extends ConsumerStatefulWidget {
  final Program program;
  final bool isPublished;

  const ProgramPublishModal({
    super.key,
    required this.program,
    this.isPublished = false,
  });

  /// Shows the publish modal dialog.
  /// Returns true if the program was successfully published/unpublished,
  /// false if cancelled, or null if dismissed.
  static Future<bool?> show(
    BuildContext context,
    Program program, {
    bool isPublished = false,
  }) {
    return showDialog<bool>(
      context: context,
      barrierColor: ProgramTheme.modalScrim(context),
      builder: (_) =>
          ProgramPublishModal(program: program, isPublished: isPublished),
    );
  }

  @override
  ConsumerState<ProgramPublishModal> createState() =>
      _ProgramPublishModalState();
}

class _ProgramPublishModalState extends ConsumerState<ProgramPublishModal> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _versionController;
  late final TextEditingController _remarkController;
  String _selectedCategory = StoreTags.app;
  bool _isLoading = false;
  String? _errorMessage;
  String? _versionError;

  late ProgramStoreReviewPhase _reviewPhase;

  /// Returns the next patch-level version bump for [v].
  /// e.g. '1.0.0' → '1.0.1', '2.3.4' → '2.3.5'.
  static String _nextPatchBump(String v) {
    final parts = v.split('.').map((s) => int.tryParse(s.trim()) ?? 0).toList();
    while (parts.length < 3) {
      parts.add(0);
    }
    return '${parts[0]}.${parts[1]}.${parts[2] + 1}';
  }

  /// Compares two semver strings. Returns:
  ///  1  if a > b
  ///  0  if a == b
  /// -1  if a < b
  static int _compareVersions(String a, String b) {
    List<int> parse(String v) =>
        v.split('.').map((s) => int.tryParse(s.trim()) ?? 0).toList();
    final av = parse(a);
    final bv = parse(b);
    for (var i = 0; i < 3; i++) {
      final ai = i < av.length ? av[i] : 0;
      final bi = i < bv.length ? bv[i] : 0;
      if (ai != bi) {
        return ai > bi ? 1 : -1;
      }
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.program.name);
    _descriptionController = TextEditingController(
      text: widget.program.description,
    );
    // On first publish: pre-fill with current version.
    // On update: pre-fill with the next patch bump so users know where to start.
    final current = widget.program.version;
    final suggestedVersion = widget.isPublished
        ? _nextPatchBump(current)
        : current;
    _versionController = TextEditingController(text: suggestedVersion);
    _remarkController = TextEditingController();

    _reviewPhase = parseProgramStoreReviewPhase(
      published: widget.program.published,
      publishStatus: widget.program.publishStatus,
    );

    // Set initial category from program tags if available
    if (widget.program.tags.isNotEmpty) {
      final primaryTag = widget.program.tags.firstWhere(
        (t) => StoreTags.primaryTags.contains(t),
        orElse: () => StoreTags.app,
      );
      _selectedCategory = primaryTag;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _versionController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  bool get _isLiveOnStore => _reviewPhase == ProgramStoreReviewPhase.published;

  bool get _isReviewPending => _reviewPhase == ProgramStoreReviewPhase.pending;

  bool get _isRejected => _reviewPhase == ProgramStoreReviewPhase.rejected;

  String get _primaryActionLabel {
    if (_isLiveOnStore) {
      return 'Publish update';
    }
    if (_isReviewPending) {
      return 'Under review';
    }
    if (_isRejected) {
      return 'Re-send for review';
    }
    return 'Submit for review';
  }

  String get _modalTitle {
    if (widget.isPublished) {
      return 'UNPUBLISH FROM STORE';
    }
    if (_isLiveOnStore) {
      return 'UPDATE STORE LISTING';
    }
    return 'SUBMIT FOR REVIEW';
  }

  String get _modalSubtitle {
    if (widget.isPublished) {
      return 'Remove this app from the store';
    }
    if (_isLiveOnStore) {
      return 'Ship a new version without replacing the listing';
    }
    return 'After approval, your mini-app goes live on the store automatically';
  }

  Future<void> _handlePublish() async {
    final allowed = await ref.ensureGenesisCompletedForFeature();
    if (!allowed || !mounted) {
      return;
    }

    // ── Ownership gate ────────────────────────────────────────────────────────
    // Installed (forked) programs cannot be published directly.
    // User must use "Duplicate" to get an owned copy first.
    if (widget.program.forkedFromId != null) {
      setState(() {
        _errorMessage =
            'You can\'t publish an installed app directly.\n'
            'Use "Duplicate" in the menu to create your own copy, then publish that.';
        _isLoading = false;
      });
      return;
    }

    if (_nameController.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Program name is required';
      });
      return;
    }

    // Version validation — always required on publish/update.
    final newVersion = _versionController.text.trim();
    if (newVersion.isEmpty) {
      setState(() => _versionError = 'Version is required');
      return;
    }
    if (_isLiveOnStore) {
      // Store update: new version must be strictly greater than current.
      final cmp = _compareVersions(newVersion, widget.program.version);
      if (cmp <= 0) {
        setState(() {
          _versionError = cmp == 0
              ? 'Version must be higher than the current v${widget.program.version}'
              : 'Version cannot be lower than the current v${widget.program.version}';
        });
        return;
      }
    }

    if (_isReviewPending) {
      setState(() {
        _errorMessage =
            'This mini-app is already waiting for review. '
            'You will be notified when it is approved or rejected.';
      });
      return;
    }
    setState(() => _versionError = null);
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // ── Graph validation gate ─────────────────────────────────────────────
    // Block publish if any node has unsatisfied required inputs so users
    // don't share broken programs to the store.
    final graph = ref.read(simpleGraphProvider(widget.program.id));
    final graphErrors = SimpleProgramExecutor.validateGraph(graph);
    if (graphErrors.isNotEmpty) {
      setState(() {
        _errorMessage =
            'Fix node issues before publishing:\n• ${graphErrors.join("\n• ")}';
        _isLoading = false;
      });
      return;
    }

    try {
      final publishService = ref.read(programsPublishServiceProvider);
      final userId = ref.read(appStateManagerProvider).userId;
      if (userId == null || userId.isEmpty) {
        setState(() {
          _errorMessage = 'You must be logged in to publish';
          _isLoading = false;
        });
        return;
      }

      final updatedTags = <String>[_selectedCategory];
      for (final tag in widget.program.tags) {
        if (!StoreTags.primaryTags.contains(tag) &&
            !updatedTags.contains(tag)) {
          updatedTags.add(tag);
        }
      }

      final newVersion = _versionController.text.trim();
      final remark = _remarkController.text.trim();
      final metadata = {
        'name': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'tags': updatedTags,
      };

      if (_isLiveOnStore) {
        final project = Map<String, dynamic>.from(
          widget.program.flnodesProject,
        );
        if (project.isNotEmpty) {
          await ref
              .read(programsCloudServiceProvider)
              .saveFlnodesProject(widget.program.id, project);
        }
        await publishService.publishVersionUpdate(
          programId: widget.program.id,
          version: newVersion,
          flnodesProject: project.isEmpty ? null : project,
          changelog: remark.isEmpty ? null : remark,
          metadata: metadata,
        );
      } else {
        final project = Map<String, dynamic>.from(
          widget.program.flnodesProject,
        );
        if (project.isNotEmpty) {
          await ref
              .read(programsCloudServiceProvider)
              .saveFlnodesProject(widget.program.id, project);
        }
        final data = await publishService.submitForStoreReview(
          programId: widget.program.id,
          remark: remark.isEmpty ? null : remark,
          metadata: metadata,
        );
        await _syncProgramPublishState(ref, data);
      }

      // Dialog can be dismissed (barrier tap) while the request runs.
      if (!mounted) {
        return;
      }
      ref.invalidate(programsCatalogLoaderProvider);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = 'Failed to publish: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  Future<void> _handleUnpublish() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final publishService = ref.read(programsPublishServiceProvider);

      await publishService.unpublishProgram(programId: widget.program.id);
      await _syncProgramPublishState(ref, const {});
      // Dialog can be dismissed (barrier tap) while the request runs.
      if (!mounted) {
        return;
      }
      ref.invalidate(programsCatalogLoaderProvider);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _errorMessage = 'Failed to unpublish: ${e.toString()}';
        _isLoading = false;
      });
    }
  }

  /// Refreshes library state so review status appears without reopening publish.
  Future<void> _syncProgramPublishState(
    WidgetRef ref,
    Map<String, dynamic> response,
  ) async {
    if (!mounted) {
      return;
    }
    var program = mergeProgramPublishFieldsFromApi(widget.program, response);

    try {
      final data = await ref
          .read(programsRepositoryProvider)
          .getProgram(widget.program.id);
      program = parseProgramFromMap(data, widget.program.id);
    } catch (_) {
      if (program.publishStatus.trim().isEmpty) {
        program = program.copyWith(publishStatus: 'pending');
      }
    }

    if (!mounted) {
      return;
    }
    ref.read(programsNotifierProvider.notifier).updateProgram(program);
    setState(() {
      _reviewPhase = reviewPhaseForProgram(program);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isPublished = widget.isPublished;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    const buttonHeight = 48.0;
    const buttonPadding = 12.0;
    final footerHeight = buttonHeight + (buttonPadding * 2) + bottomInset;
    final dialogHeight = (MediaQuery.of(context).size.height * 0.75).clamp(
      440.0,
      720.0,
    );

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        constraints: BoxConstraints(maxWidth: 440, maxHeight: dialogHeight),
        decoration: BoxDecoration(
          color: ProgramTheme.modalBackground(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.3),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    _modalTitle,
                    style: ProgramTheme.sheetTitle(context).copyWith(
                      fontSize: AppConstants.getTitleSize(context),
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _modalSubtitle,
                    style: ProgramTheme.sheetSubtitle(context)
                        .copyWith(fontSize: AppConstants.getBodySize(context)),
                  ),
                ],
              ),
            ).retro(RetroAnimationStyle.slidePixel, duration: 400.ms),

            // Content
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        20,
                        20,
                        20 + footerHeight,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!isPublished) ...[
                            _buildReviewStatusBanner(),
                            const SizedBox(height: 16),
                          ],
                          // Name input
                          BaseInput(
                            controller: _nameController,
                            labelText: 'App Name',
                            hintText: 'Enter a name for the store',
                            prefixIcon: const Icon(
                              Icons.label_outline,
                              size: 20,
                            ),
                            labelStyle: ProgramTheme.sheetSubtitle(context),
                            style: ProgramTheme.metaValue(context),
                            hintStyle: ProgramTheme.sheetSubtitle(context),
                            backgroundColor: ProgramTheme.insetSurface(context),
                            borderColor: AppColors.primary.withValues(
                              alpha: 0.3,
                            ),
                            focusedBorderColor: AppColors.primary,
                            enabled: !isPublished && !_isReviewPending,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Name is required';
                              }
                              return null;
                            },
                          ).retro(
                            RetroAnimationStyle.fadePixel,
                            duration: 300.ms,
                            delay: 100.ms,
                          ),
                          const SizedBox(height: 16),

                          // Description input
                          BaseInput(
                            controller: _descriptionController,
                            labelText: 'Description',
                            hintText: 'Describe your app',
                            prefixIcon: const Icon(
                              Icons.description_outlined,
                              size: 20,
                            ),
                            maxLines: 4,
                            minLines: 3,
                            labelStyle: ProgramTheme.sheetSubtitle(context),
                            style: ProgramTheme.metaValue(context),
                            hintStyle: ProgramTheme.sheetSubtitle(context),
                            backgroundColor: ProgramTheme.insetSurface(context),
                            borderColor: AppColors.primary.withValues(
                              alpha: 0.3,
                            ),
                            focusedBorderColor: AppColors.primary,
                            enabled: !isPublished && !_isReviewPending,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Description is required';
                              }
                              return null;
                            },
                          ).retro(
                            RetroAnimationStyle.fadePixel,
                            duration: 300.ms,
                            delay: 200.ms,
                          ),
                          const SizedBox(height: 16),
                          if (!isPublished && !_isLiveOnStore) ...[
                            BaseInput(
                              controller: _remarkController,
                              labelText: 'Note for reviewers (optional)',
                              hintText: 'Describe what your mini-app does',
                              prefixIcon: const Icon(
                                Icons.rate_review_outlined,
                                size: 20,
                              ),
                              maxLines: 2,
                              enabled: !_isReviewPending,
                              labelStyle: ProgramTheme.sheetSubtitle(context),
                              style: ProgramTheme.metaValue(context),
                              backgroundColor: ProgramTheme.insetSurface(
                                context,
                              ),
                              borderColor: AppColors.primary.withValues(
                                alpha: 0.3,
                              ),
                              focusedBorderColor: AppColors.primary,
                            ),
                            const SizedBox(height: 16),
                          ],
                          // ── Version (publish & update) ──────────────
                          if (true) ...[
                            const SizedBox(height: 16),
                            BaseInput(
                              controller: _versionController,
                              labelText: _isLiveOnStore
                                  ? 'New version (must be > v${widget.program.version})'
                                  : 'Version (e.g. 1.0.0)',
                              hintText: _isLiveOnStore
                                  ? 'e.g. ${_ProgramPublishModalState._nextPatchBump(widget.program.version)}'
                                  : widget.program.version,
                              prefixIcon: const Icon(Icons.tag, size: 20),
                              errorText: _versionError,
                              labelStyle: ProgramTheme.sheetSubtitle(context),
                              style: ProgramTheme.metaValue(context),
                              hintStyle: ProgramTheme.sheetSubtitle(context),
                              backgroundColor: ProgramTheme.insetSurface(
                                context,
                              ),
                              borderColor: _versionError != null
                                  ? Colors.redAccent.withValues(alpha: 0.5)
                                  : AppColors.primary.withValues(alpha: 0.3),
                              focusedBorderColor: _versionError != null
                                  ? Colors.redAccent
                                  : AppColors.primary,
                            ).retro(
                              RetroAnimationStyle.fadePixel,
                              duration: 300.ms,
                              delay: 250.ms,
                            ),
                          ],

                          // ── Unpublish impact warning ─────────────────────────
                          if (isPublished) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: ProgramTheme.warning.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: ProgramTheme.warning.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    color: ProgramTheme.warning,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Unpublishing will make this app inaccessible to everyone who installed it. They will see an \'Unavailable\' notice and be notified. Access is restored when you re-publish.',
                                      style:
                                          AppTypography.body(
                                            context,
                                            fontSize: 11,
                                          ).copyWith(
                                            fontFamily: 'Courier',
                                            color: ProgramTheme.warning
                                                .withValues(alpha: 0.95),
                                            height: 1.4,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ).retro(
                              RetroAnimationStyle.fadePixel,
                              duration: 300.ms,
                              delay: 250.ms,
                            ),
                          ],

                          // Category dropdown
                          if (!isPublished) ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'CATEGORY',
                                  style: ProgramTheme.metaLabel(context)
                                      .copyWith(
                                        fontSize: AppConstants.getSubtitleSize(
                                          context,
                                        ),
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ProgramTheme.insetSurface(context),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.3,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: _selectedCategory,
                                      isExpanded: true,
                                      dropdownColor: ProgramTheme.cardSurface(
                                        context,
                                      ),
                                      icon: Icon(
                                        Icons.arrow_drop_down,
                                        color: AppColors.textSecondary(context),
                                      ),
                                      style: ProgramTheme.metaValue(context)
                                          .copyWith(
                                            fontSize: AppConstants.getBodySize(
                                              context,
                                            ),
                                          ),
                                      onChanged: (value) {
                                        if (value != null) {
                                          setState(
                                            () => _selectedCategory = value,
                                          );
                                        }
                                      },
                                      items: StoreTags.primaryTags.map((tag) {
                                        return DropdownMenuItem(
                                          value: tag,
                                          child: Text(
                                            StoreTags.displayName(tag),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ],
                            ).retro(
                              RetroAnimationStyle.fadePixel,
                              duration: 300.ms,
                              delay: 300.ms,
                            ),
                          ],

                          if (_errorMessage != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              _errorMessage!,
                              style: AppTypography.body(context, fontSize: 12)
                                  .copyWith(
                                    fontFamily: 'Courier',
                                    color: Colors.redAccent,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  // Action Buttons
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      buttonPadding + (bottomInset > 0 ? 4 : 0),
                    ),
                    decoration: BoxDecoration(
                      color: ProgramTheme.insetSurface(context),
                      border: Border(
                        top: BorderSide(
                          color: AppColors.primary.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: BaseButton(
                            text: 'Cancel',
                            onPressed: _isLoading
                                ? null
                                : () => Navigator.of(context).pop(false),
                            primaryColor: Colors.grey,
                            width: double.infinity,
                            height: buttonHeight,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: BaseButton(
                            text: isPublished
                                ? 'Unpublish'
                                : _primaryActionLabel,
                            loading: _isLoading,
                            onPressed: _isLoading
                                ? null
                                : (isPublished
                                      ? _handleUnpublish
                                      : (_isReviewPending
                                            ? null
                                            : _handlePublish)),
                            primaryColor: isPublished
                                ? ProgramTheme.warning
                                : ProgramTheme.success,
                            width: double.infinity,
                            height: buttonHeight,
                          ),
                        ),
                      ],
                    ),
                  ).retro(
                    RetroAnimationStyle.slidePixel,
                    duration: 400.ms,
                    delay: 500.ms,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewStatusBanner() {
    final label = programStoreReviewPhaseLabel(_reviewPhase);
    Color accent;
    IconData icon;
    switch (_reviewPhase) {
      case ProgramStoreReviewPhase.pending:
        accent = ProgramTheme.warning;
        icon = Icons.hourglass_top_rounded;
        break;
      case ProgramStoreReviewPhase.approved:
        accent = ProgramTheme.success;
        icon = Icons.verified_outlined;
        break;
      case ProgramStoreReviewPhase.rejected:
        accent = Colors.redAccent;
        icon = Icons.block_flipped;
        break;
      case ProgramStoreReviewPhase.published:
        accent = AppColors.primary;
        icon = Icons.storefront_outlined;
        break;
      default:
        accent = AppColors.primary;
        icon = Icons.info_outline;
    }

    final remark = widget.program.publishRemark?.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: accent, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.body(context, fontSize: 12).copyWith(
                    fontFamily: 'Courier',
                    fontWeight: FontWeight.bold,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (remark != null && remark.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              remark,
              style: AppTypography.body(context, fontSize: 11).copyWith(
                fontFamily: 'Courier',
                color: ProgramTheme.textSecondary(context),
                height: 1.35,
              ),
            ),
          ],
          if (_reviewPhase == ProgramStoreReviewPhase.draft ||
              _reviewPhase == ProgramStoreReviewPhase.rejected) ...[
            const SizedBox(height: 8),
            Text(
              'Your app goes live on the store as soon as a reviewer approves it. '
              'You do not need a separate publish step.',
              style: AppTypography.body(context, fontSize: 11).copyWith(
                fontFamily: 'Courier',
                color: ProgramTheme.textSecondary(context),
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
