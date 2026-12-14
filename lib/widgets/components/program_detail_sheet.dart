import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_likes_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/program_author_artwork.dart';
import 'package:noa/features/programs/ui/widgets/program_detail_sheet_header_actions.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';
import 'package:noa/features/programs/ui/widgets/program_info_sheet_actions.dart';
import 'package:noa/features/programs/ui/widgets/program_library_review_status_banner.dart';
import 'package:noa/features/programs/utils/program_like_target.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';

/// Shared detail bottom-sheet for a program.
///
/// • [isStoreView] = false  → Library view: STEPS · VERSION · CREATED · UPDATED
///   + Published/Private badge, Developed By (if forked), What's New.
/// • [isStoreView] = true   → Store view: VERSION · FORKS · LIKES + author
///   subtitle, description, What's New, tags.
///
/// All colours are derived from the theme, NOT from the program accent colour,
/// except for the accent-coloured header border / drag handle (decorative only).
class ProgramDetailSheet extends ConsumerStatefulWidget {
  final Program program;
  final ProgramGridCardMode mode;
  final VoidCallback? onDelete;
  final ProgramSheetStoreCallbacks? storeCallbacks;

  /// Legacy alias — prefer [mode].
  bool get isStoreView => mode == ProgramGridCardMode.store;

  const ProgramDetailSheet({
    super.key,
    required this.program,
    this.mode = ProgramGridCardMode.library,
    this.onDelete,
    this.storeCallbacks,
  });

  // ── Static show helper ────────────────────────────────────────────────────

  static Future<void> show(
    BuildContext context, {
    required Program program,
    ProgramGridCardMode mode = ProgramGridCardMode.library,
    VoidCallback? onDelete,
    ProgramSheetStoreCallbacks? storeCallbacks,
    @Deprecated('Use mode instead') bool isStoreView = false,
  }) {
    final resolvedMode = isStoreView ? ProgramGridCardMode.store : mode;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator:
          true, // renders above all in-route widgets (search bar, etc.)
      useSafeArea: false,
      backgroundColor: Colors.transparent,
      barrierColor: ProgramTheme.modalScrim(context),
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 1.0, // full screen — no cutoff
        expand: false,
        snap: true,
        snapSizes: const [0.65, 1.0],
        builder: (_, controller) => ProgramDetailSheet(
          program: program,
          mode: resolvedMode,
          onDelete: onDelete,
          storeCallbacks: storeCallbacks,
        ),
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  static String _fmt(DateTime dt) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${dt.day} ${m[dt.month - 1]} ${dt.year}';
  }

  static List<Map<String, dynamic>> _parseHistory(Program program) {
    // Prefer the Freezed-model versionHistory list first
    final modelHistory = program.versionHistory;
    if (modelHistory.isNotEmpty) {
      final result = <Map<String, dynamic>>[];
      for (final raw in modelHistory) {
        try {
          result.add(jsonDecode(raw) as Map<String, dynamic>);
        } catch (_) {}
      }
      if (result.isNotEmpty) {
        return result;
      }
    }

    // Fallback: read from flnodesProject blob (store fetched programs)
    final result = <Map<String, dynamic>>[];
    try {
      final raw = program.flnodesProject['versionHistory'];
      if (raw is List) {
        for (final item in raw) {
          if (item is String) {
            result.add(jsonDecode(item) as Map<String, dynamic>);
          } else if (item is Map<String, dynamic>) {
            result.add(item);
          }
        }
      }
    } catch (_) {}
    return result;
  }

  @override
  ConsumerState<ProgramDetailSheet> createState() => _ProgramDetailSheetState();
}

class _ProgramDetailSheetState extends ConsumerState<ProgramDetailSheet> {
  // Index into _parseHistory list — 0 = latest
  int _selectedVersionIndex = 0;

  bool get isStoreView => widget.mode == ProgramGridCardMode.store;

  Program _resolveLiveProgram() {
    if (!isStoreView) {
      return ref.watch(programByIdProvider(widget.program.id)) ??
          widget.program;
    }
    final catalog = ref.watch(publishedProgramsCatalogProvider);
    if (catalog case AsyncData<List<Program>>(:final value)) {
      for (final p in value) {
        if (p.id == widget.program.id) {
          return p;
        }
      }
    }
    return widget.program;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final program = _resolveLiveProgram();

    // ── Theme-derived palette (NOT accent-based for content) ─────────────────
    final Color bg = ProgramTheme.sheetBackground(context);
    final Color surface = ProgramTheme.insetSurface(context);
    final Color borderClr = ProgramTheme.border(context);
    final Color divClr = ProgramTheme.divider(context);
    final Color textPrimary = ProgramTheme.textPrimary(context);
    final Color textSecondary = ProgramTheme.textSecondary(context);
    final Color labelClr = ProgramTheme.labelMuted(context);

    final authorName = program.authorName.trim().isNotEmpty
        ? program.authorName.trim()
        : (program.flnodesProject['authorName'] as String? ?? '').trim();

    final forkedFromId = program.forkedFromId ?? '';
    final likeTargetId = programLikeTargetId(program);

    final likeCount = '${program.likeCount}';
    final isLiked = program.isLiked;

    final forkedFromLabel = program.forkedFromName.trim().isNotEmpty
        ? program.forkedFromName.trim()
        : null;
    final originalNameAsync =
        (!isStoreView && forkedFromId.isNotEmpty && forkedFromLabel == null)
        ? ref.watch(originalProgramNameProvider(forkedFromId))
        : const AsyncValue<String?>.data(null);
    final originalName =
        forkedFromLabel ??
        originalNameAsync.when(
          data: (n) => n,
          loading: () => null,
          error: (_, _) => null,
        );

    final history = ProgramDetailSheet._parseHistory(program);

    // Clamp selection to valid range (history may change)
    final safeIdx = history.isEmpty
        ? 0
        : _selectedVersionIndex.clamp(0, history.length - 1);
    final versionEntry = history.isNotEmpty ? history[safeIdx] : null;

    final changelog = versionEntry?['changelog'] as String? ?? '';
    final publishedAt = versionEntry?['publishedAt'] as String?;
    String dateStr = '';
    if (publishedAt != null) {
      final dt = DateTime.tryParse(publishedAt);
      if (dt != null) {
        dateStr = ProgramDetailSheet._fmt(dt);
      }
    }

    return SafeArea(
      bottom: false,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Drag handle ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: borderClr,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),

            // ── Header ───────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProgramAuthorArtwork(
                    program: program,
                    size: 80,
                    useRoundedClip: false,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                program.name,
                                style: AppTypography.pageTitle(
                                  context,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            ProgramDetailSheetHeaderActions(
                              program: program,
                              mode: widget.mode,
                              storeCallbacks: widget.storeCallbacks,
                              onDismissSheet: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                        if (program.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            program.description.trim(),
                            style: AppTypography.body(
                              context,
                              fontSize: 11,
                              color: textSecondary,
                            ).copyWith(height: 1.35),
                          ),
                        ] else if (forkedFromId.isNotEmpty &&
                            (originalName?.isNotEmpty ?? false)) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Remix of $originalName',
                            style: AppTypography.body(
                              context,
                              fontSize: 11,
                              color: textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            Divider(height: 1, color: divClr),

            // ── Scrollable body ───────────────────────────────────────────────
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                children: [
                  if (!isStoreView &&
                      forkedFromId.isEmpty &&
                      programShowsLibraryReviewChip(program)) ...[
                    ProgramLibraryReviewStatusBanner(program: program),
                    const SizedBox(height: 12),
                  ],

                  if (isStoreView &&
                      widget.storeCallbacks?.installStatus?.label != null) ...[
                    _StoreInstallStatusChip(
                      label: widget.storeCallbacks!.installStatus!.label!,
                      color: widget.storeCallbacks!.installStatus!.statusColor(
                        context,
                      ),
                      icon: widget.storeCallbacks!.installStatus!.icon,
                    ),
                    const SizedBox(height: 14),
                  ],

                  // ── Stat tiles (unified Library + Store layout) ─────────────
                  if (isStoreView && history.length > 1)
                    _VersionDropdownTile(
                      history: history,
                      selectedIndex: safeIdx,
                      labelClr: labelClr,
                      surface: surface,
                      border: borderClr,
                      textPrimary: textPrimary,
                      onChanged: (i) =>
                          setState(() => _selectedVersionIndex = i),
                    )
                  else
                    _SheetTile(
                      label: 'VERSION',
                      value: program.version.isNotEmpty
                          ? 'v${program.version}'
                          : '—',
                      icon: Icons.new_releases_outlined,
                      labelClr: labelClr,
                      surface: surface,
                      border: borderClr,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _SheetTile(
                          label: 'CREATED',
                          value: program.createdAt != null
                              ? ProgramDetailSheet._fmt(program.createdAt!)
                              : '—',
                          icon: Icons.schedule_outlined,
                          labelClr: labelClr,
                          surface: surface,
                          border: borderClr,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _SheetTile(
                          label: 'UPDATED',
                          value: program.updatedAt != null
                              ? ProgramDetailSheet._fmt(program.updatedAt!)
                              : '—',
                          icon: Icons.update_rounded,
                          labelClr: labelClr,
                          surface: surface,
                          border: borderClr,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            ref
                                .read(programLikesControllerProvider.notifier)
                                .toggle(
                                  likeTargetId,
                                  isCurrentlyLiked: isLiked,
                                );
                          },
                          child: _LikeSheetTile(
                            label: isLiked ? 'LIKED' : 'LIKES',
                            value: likeCount,
                            isLiked: isLiked,
                            labelClr: labelClr,
                            surface: surface,
                            textPrimary: textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _secondaryMetaTile(
                          context,
                          program: program,
                          labelClr: labelClr,
                          surface: surface,
                          textPrimary: textPrimary,
                          textSecondary: textSecondary,
                          authorName: authorName,
                        ),
                      ),
                    ],
                  ),
                  if (forkedFromId.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'FORKED FROM',
                            style: ProgramTheme.metaLabel(context).copyWith(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              originalName ?? '—',
                              style: ProgramTheme.metaValue(context).copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (program.forkedFromVersion != null &&
                              program.forkedFromVersion!.isNotEmpty)
                            Text(
                              'v${program.forkedFromVersion}',
                              style: AppTypography.body(
                                context,
                                fontSize: 10,
                              ).copyWith(color: textSecondary),
                            ),
                        ],
                      ),
                    ),
                  ],

                  // ── Tags ────────────────────────────────────────────────────
                  if (program.tags.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _SheetSection(
                      label: 'TAGS',
                      icon: Icons.label_outline,
                      labelClr: labelClr,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: program.tags.map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: borderClr),
                            ),
                            child: Text(
                              tag,
                              style: ProgramTheme.tagLabel(context)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  // ── What's New ───────────────────────────────────────────────
                  if (changelog.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _SheetSection(
                      label: "WHAT'S NEW",
                      icon: Icons.auto_awesome_outlined,
                      labelClr: labelClr,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (dateStr.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text(
                                dateStr,
                                style: AppTypography.body(context, fontSize: 11)
                                    .copyWith(
                                      fontFamily: 'Courier',
                                      color: textSecondary,
                                    ),
                              ),
                            ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: borderClr),
                            ),
                            child: Text(
                              changelog,
                              style: AppTypography.body(
                                context,
                                fontSize: 12,
                              ).copyWith(fontFamily: 'Courier'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),
                  ProgramInfoSheetActions(
                    program: program,
                    mode: widget.mode,
                    onDelete: widget.onDelete,
                    storeCallbacks: widget.storeCallbacks,
                    onDismissSheet: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _secondaryMetaTile(
    BuildContext context, {
    required Program program,
    required Color labelClr,
    required Color surface,
    required Color textPrimary,
    required Color textSecondary,
    required String authorName,
  }) {
    if (!isStoreView && program.forkedFromId == null) {
      return _SheetTile(
        label: 'STATUS',
        value: program.published ? 'Published' : 'Private',
        icon: Icons.circle_outlined,
        labelClr: labelClr,
        surface: surface,
        border: ProgramTheme.border(context),
        textPrimary: textPrimary,
        textSecondary: textSecondary,
      );
    }

    if (authorName.isNotEmpty) {
      return _SheetTile(
        label: 'AUTHOR',
        value: authorName,
        icon: Icons.person_outline_rounded,
        labelClr: labelClr,
        surface: surface,
        border: ProgramTheme.border(context),
        textPrimary: textPrimary,
        textSecondary: textSecondary,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
      ),
      height: 58,
    );
  }
}

// ── _StoreInstallStatusChip ──────────────────────────────────────────────────

class _StoreInstallStatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const _StoreInstallStatusChip({
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: ProgramTheme.chipLabel(
              context,
            ).copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}

// ── _SheetSection ────────────────────────────────────────────────────────────

class _SheetSection extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color labelClr;
  final Widget child;

  const _SheetSection({
    required this.label,
    required this.icon,
    required this.labelClr,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: labelClr),
            const SizedBox(width: 5),
            Text(
              label,
              style: ProgramTheme.metaLabel(context).copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

// ── _LikeSheetTile ───────────────────────────────────────────────────────────

class _LikeSheetTile extends StatelessWidget {
  final String label;
  final String value;
  final bool isLiked;
  final Color labelClr;
  final Color surface;
  final Color textPrimary;

  const _LikeSheetTile({
    required this.label,
    required this.value,
    required this.isLiked,
    required this.labelClr,
    required this.surface,
    required this.textPrimary,
  });

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.accent;
    final tileSurface = isLiked ? accent.withValues(alpha: 0.16) : surface;
    final iconColor = isLiked ? accent : labelClr;
    final labelColor = isLiked ? accent : labelClr;
    final valueColor = isLiked ? accent : textPrimary;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tileSurface,
        borderRadius: BorderRadius.circular(10),
        border: isLiked
            ? Border.all(color: accent.withValues(alpha: 0.55))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isLiked ? Icons.thumb_up : Icons.thumb_up_outlined,
                size: 12,
                color: iconColor,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: ProgramTheme.metaLabel(context).copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: labelColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: ProgramTheme.metaValue(context).copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ── _SheetTile ───────────────────────────────────────────────────────────────

class _SheetTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color labelClr;
  final Color surface;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const _SheetTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.labelClr,
    required this.surface,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 11, color: labelClr),
              const SizedBox(width: 4),
              Text(
                label,
                style: ProgramTheme.metaLabel(context).copyWith(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: labelClr,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: ProgramTheme.metaValue(context)
                .copyWith(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

// ── _VersionDropdownTile ─────────────────────────────────────────────────────

class _VersionDropdownTile extends StatelessWidget {
  final List<Map<String, dynamic>> history;
  final int selectedIndex;
  final Color labelClr;
  final Color surface;
  final Color border;
  final Color textPrimary;
  final ValueChanged<int> onChanged;

  const _VersionDropdownTile({
    required this.history,
    required this.selectedIndex,
    required this.labelClr,
    required this.surface,
    required this.border,
    required this.textPrimary,
    required this.onChanged,
  });

  String _tag(int i) {
    final t = (history[i]['tag'] as String?) ?? '';
    return t.isEmpty ? 'v?' : 'v$t';
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _showPicker(context),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.new_releases_outlined, size: 11, color: labelClr),
                const SizedBox(width: 4),
                Text(
                  'VERSION',
                  style: ProgramTheme.metaLabel(context).copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: labelClr,
                  ),
                ),
                const Spacer(),
                Icon(Icons.expand_more_rounded, size: 14, color: labelClr),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              _tag(selectedIndex),
              style: ProgramTheme.metaValue(context)
                  .copyWith(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  void _showPicker(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: ProgramTheme.modalScrim(context),
      builder: (ctx) {
        return SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: ProgramTheme.cardSurface(ctx),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ProgramTheme.border(ctx),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Icon(
                        Icons.history_rounded,
                        size: 16,
                        color: ProgramTheme.labelMuted(ctx),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'VERSION HISTORY',
                        style: ProgramTheme.metaLabel(ctx).copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, i) {
                    final tag = _tag(i);
                    final publishedAt = history[i]['publishedAt'] as String?;
                    String dateLabel = '';
                    if (publishedAt != null) {
                      final dt = DateTime.tryParse(publishedAt);
                      if (dt != null) {
                        dateLabel =
                            '${dt.day} ${_monthAbbr(dt.month)} ${dt.year}';
                      }
                    }
                    final isSelected = i == selectedIndex;
                    return GestureDetector(
                      onTap: () {
                        Navigator.pop(ctx);
                        onChanged(i);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? ProgramTheme.insetSurface(ctx)
                              : ProgramTheme.insetSurface(ctx)
                                    .withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected
                                ? ProgramTheme.border(ctx)
                                : ProgramTheme.divider(ctx),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (isSelected)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: ProgramTheme.textSecondary(ctx),
                                ),
                              ),
                            Text(
                              tag,
                              style: ProgramTheme.metaValue(ctx).copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (dateLabel.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Text(
                                dateLabel,
                                style: AppTypography.body(ctx, fontSize: 11)
                                    .copyWith(
                                      fontFamily: 'Courier',
                                      color: ProgramTheme.textSecondary(ctx),
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _monthAbbr(int month) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return m[month - 1];
  }
}

// ── Public re-exports (keep backward compat for any outside uses) ────────────

// These are now internal-only — expose only what's needed externally.
// SheetSection / SheetTile previously exported are now private.
// If any external file referenced them, update those imports.
