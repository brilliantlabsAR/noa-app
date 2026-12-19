import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/core/utils/app_icons.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/avatar/providers/avatar_poses_provider.dart';
import 'package:noa/features/library/providers/library_search_query_provider.dart';
import 'package:noa/features/library/providers/pending_program_create_provider.dart';
import 'package:noa/features/library/theme/library_theme.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/providers/pending_store_program_provider.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
// Replaced Pixel3DButton with retro-styled buttons
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/providers/programs_session_host.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/features/programs/providers/quick_build_plans_provider.dart';
import 'package:noa/features/programs/providers/run_popup_open_provider.dart';
import 'package:noa/features/programs/providers/run_popup_request_provider.dart';
import 'package:noa/features/programs/providers/store_install_provider.dart';
import 'package:noa/features/library/widgets/store_install_feedback.dart';
import 'package:noa/features/library/widgets/store_install_flight.dart';
import 'package:noa/features/library/widgets/store_install_progress.dart';
import 'package:noa/features/programs/services/program_record_ensurer.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';
import 'package:noa/features/programs/services/programs_publish_service.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/node_catalog/node_catalog_tour_host.dart';
import 'package:noa/features/programs/ui/widgets/program_author_artwork.dart';
import 'package:noa/features/programs/ui/widgets/program_creation_modal.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';
import 'package:noa/features/programs/ui/widgets/program_library_grid_card.dart';
import 'package:noa/features/programs/ui/widgets/program_version_picker.dart'
    show VersionSnapshot;
import 'package:noa/features/programs/ui/widgets/run_popup/mini_app_run_launcher.dart';
import 'package:noa/features/programs/utils/program_store_install_status.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/components/base_button.dart' as base;
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/widgets/components/program_detail_sheet.dart';
import 'package:noa/widgets/global/header_action_slot.dart';
import 'package:noa/widgets/global/header_aware_content.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

class LibraryPage extends ConsumerStatefulWidget {
  final Function(int)? onNavigateToPage;

  const LibraryPage({super.key, this.onNavigateToPage});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage>
    with AutomaticKeepAliveClientMixin {
  final _log = Logger('LibraryPage');
  bool _showLibrary = true; // true = Library tab, false = Store tab
  String? _selectedStoreTag; // null = "All", or a StoreTags value

  /// Typing pauses this long before the store is searched on the server.
  static const Duration _storeSearchDelay = Duration(milliseconds: 350);
  Timer? _storeSearchTimer;

  /// The search text once typing has paused: the Library searches the
  /// server with it, so apps on pages not loaded yet are found too.
  String _settledSearch = '';

  /// The next store page loads once the list is this close to its end.
  static const double _storeLoadMoreExtent = 600;

  // GlobalKeys for the version badge on each store card (popup anchor).
  final Map<String, VersionSnapshot?> _selectedVersions = {};
  // Set of store programIds that the current user OWNS (published, not forked).
  final Set<String> _ownedPublishedIds = {};
  // Store programIds currently being installed → shows progress overlay.
  final Set<String> _installingIds = {};

  /// Store cards by program id, so an installed one can fly from where it is.
  final Map<String, GlobalKey> _storeCardKeys = {};
  final Map<String, int> _storeCardColorIndex = {};

  /// Bumped when an app lands in the Library tab: the tab gives a bounce.
  int _libraryTabBump = 0;

  /// How long an installed app's card stays checked before it flies.
  static const Duration _installDoneHold = Duration(milliseconds: 520);

  /// How long the new app's card is pointed out once Library is open.
  static const Duration _newAppHighlight = Duration(seconds: 3);
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final pending = ref.read(pendingStoreProgramIdProvider);
      if (pending != null && pending.isNotEmpty) {
        _handlePendingStoreProgram(pending);
      }
      _claimHeaderAction();
      if (ref.read(pendingProgramCreateProvider)) {
        _openPendingProgramCreate();
      }
    });
  }

  /// Checklist "Make a mini app": open the new-app form once the swipe here
  /// has settled (the form is a modal; opening mid-swipe looks broken).
  void _openPendingProgramCreate() {
    ref.read(pendingProgramCreateProvider.notifier).clear();
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      if (!mounted) {
        return;
      }
      _createNewProgram(context);
    });
  }

  /// "New Program" belongs in the header's action slot, beside the LAB logo.
  /// The header paints above page content, so the
  /// button has to live there or its taps never arrive.
  void _claimHeaderAction() {
    _log.info('[HEADER_ACTION] Mini Apps claimed the header "+" slot');
    final slot = ref.read(headerActionSlotProvider.notifier);
    _headerSlot = slot;
    slot.set(
      HeaderAction(
        owner: this,
        routePrefix: RouteConstants.tools,
        tooltip: 'New Program',
        fill: AppColors.primary.withValues(alpha: 0.5),
        border: AppColors.primary,
        onTap: () => _createNewProgram(context),
        icon: AppIcons.icon(
          AppIcons.addBold,
          color: AppColors.textOnPrimary,
          size: 14,
        ),
      ),
    );
  }

  /// Held from the claim: `ref` is unusable in [dispose] (Riverpod 3 throws
  /// once the element is unmounted), which left a stale "+" on a dead page.
  HeaderActionSlot? _headerSlot;

  @override
  void dispose() {
    _storeSearchTimer?.cancel();
    final slot = _headerSlot;
    if (slot != null) {
      // After the frame: providers cannot change while the tree finalizes.
      Future.microtask(() => slot.clear(this));
    }
    super.dispose();
  }

  bool _canAutoOpenRunPopup() {
    if (!_showLibrary || ref.read(runPopupOpenProvider) != null) {
      return false;
    }
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return false;
    }
    // Sheets, dialogs and the editor all sit on the root navigator.
    if (Navigator.of(context, rootNavigator: true).canPop()) {
      return false;
    }
    final pages = ref.read(pageControllerProvider);
    if (!pages.hasClients ||
        pages.page?.round() != HeaderBrandConstants.miniAppPageIndex) {
      return false;
    }
    final overlay = ref.read(activeOverlayKindProvider);
    return overlay == ActiveOverlayKind.none ||
        overlay == ActiveOverlayKind.program;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final searchQuery = ref.watch(librarySearchQueryProvider);

    // Rebuild installed/owned index when library programs change.
    ref.listen(programsNotifierProvider, (prev, next) {
      _rebuildInstalledIndex(next.programsById);
    });

    // Voice-started run: pop its card up, but only when the user is looking
    // at the Library with nothing else on top. Tap runs open it themselves.
    ref.listen(programRunStatusProvider, (prev, next) {
      final started =
          next != null &&
          next.isActive &&
          (prev == null || prev.runId != next.runId || !prev.isActive);
      if (!started) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _canAutoOpenRunPopup()) {
          MiniAppRunLauncher.open(context, next.programId);
        }
      });
    });

    // The chat's run chip asked for this run's popup ("View"). The page
    // swipe is still settling, so open it after a short beat.
    ref.listen<String?>(runPopupRequestProvider, (prev, next) {
      if (next == null) {
        return;
      }
      ref.read(runPopupRequestProvider.notifier).clear();
      Future<void>.delayed(const Duration(milliseconds: 450), () {
        if (!context.mounted ||
            !_showLibrary ||
            ref.read(runPopupOpenProvider) != null) {
          return;
        }
        MiniAppRunLauncher.open(context, next);
      });
    });

    // Store search covers every page, so it runs on the server.
    ref.listen<String>(librarySearchQueryProvider, (prev, next) {
      _storeSearchTimer?.cancel();
      _storeSearchTimer = Timer(_storeSearchDelay, () {
        if (mounted) {
          setState(() => _settledSearch = next.trim());
          unawaited(
            ref.read(publishedProgramsCatalogProvider.notifier).setSearch(next),
          );
        }
      });
    });

    ref.listen<bool>(pendingProgramCreateProvider, (prev, next) {
      if (next) {
        _openPendingProgramCreate();
      }
    });

    // Store deeplink → open listing sheet after landing on Tools.
    ref.listen<String?>(pendingStoreProgramIdProvider, (prev, next) {
      if (next == null || next.isEmpty) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _handlePendingStoreProgram(next);
      });
    });

    return Scaffold(
      // Let AppBackground (from NavigationShell) show through
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // First-run tour: MiniApp building blocks, after the MiniApps coach.
          // Positioned and zero-size: a non-positioned child would size this
          // Stack (it would shrink to 0×0 and take the grid with it).
          const Positioned(
            left: 0,
            top: 0,
            width: 0,
            height: 0,
            child: NodeCatalogTourHost(),
          ),
          // Full-bleed list: fills the page and scrolls *under* the tab row,
          // the header and the search bar, fading toward the screen edges
          // like Noa's chat.
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              onNotification: _onListScroll,
              child: _EdgeFade(
                solidFrom: ProgramMiniAppGridLayout.tabsTop(context),
                solidUntil: ProgramMiniAppGridLayout.bottomChromeHeight(
                  context,
                ),
                child: HeaderAwareContent(
                  scrollable: true,
                  padding: EdgeInsets.only(
                    left: ProgramMiniAppGridLayout.sidePadding,
                    right: ProgramMiniAppGridLayout.sidePadding,
                    top: ProgramMiniAppGridLayout.gridTopPadding(context),
                    // Clear the search bar, the home indicator and the fade
                    // above the bar so the last row ends fully visible.
                    bottom:
                        ProgramMiniAppGridLayout.bottomChromeHeight(context) +
                        _EdgeFade.bottomFadeLead +
                        ProgramMiniAppGridLayout.rowSpacing,
                  ),
                  suppressHeaderPadding: true,
                  useBottomSafeArea: false,
                  // Content based on selected tab — single key so coach marks
                  // track the visible grid (Library or Store) correctly.
                  child: KeyedSubtree(
                    key: ref.read(coachMarkKeysProvider).miniAppsLibraryAreaKey,
                    child: _showLibrary
                        ? _buildEmbeddedPrograms(context, searchQuery)
                        : _buildStorePrograms(context, searchQuery),
                  ),
                ),
              ),
            ),
          ),
          // Library / Store toggle — floats over the grid, which passes
          // behind it. Opaque, so a card never shows through a button.
          Positioned(
            top: ProgramMiniAppGridLayout.tabsTop(context),
            left: 24,
            right: 24,
            child: KeyedSubtree(
              key: ref.read(coachMarkKeysProvider).miniAppsTabsRowKey,
              child: LibraryTabBounce(
                bump: _libraryTabBump,
                child: SlidingPillSegmentedControl<bool>(
                  selected: _showLibrary,
                  onSelected: (showLibrary) {
                    if (showLibrary && !_showLibrary) {
                      _clearNewAppHighlightSoon();
                    }
                    if (!showLibrary && _showLibrary) {
                      unawaited(
                        ref
                            .read(publishedProgramsCatalogProvider.notifier)
                            .refreshInBackground(),
                      );
                    }
                    setState(() => _showLibrary = showLibrary);
                  },
                  segments: [
                    PillSegment<bool>(
                      value: true,
                      label: 'Library',
                      iconBuilder: (color) =>
                          Icon(Icons.apps_rounded, size: 18, color: color),
                    ),
                    PillSegment<bool>(
                      value: false,
                      label: 'Store',
                      iconBuilder: (color) => Icon(
                        Icons.storefront_outlined,
                        size: 18,
                        color: color,
                      ),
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

  /// Store tab near the end of the list: fetch its next page.
  bool _onListScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical ||
        notification.metrics.extentAfter >= _storeLoadMoreExtent) {
      return false;
    }
    if (!_showLibrary) {
      unawaited(ref.read(publishedProgramsCatalogProvider.notifier).loadMore());
    } else if (_settledSearch.isEmpty) {
      unawaited(ref.read(ownProgramsPagerProvider.notifier).loadMore());
    }
    return false;
  }

  /// Store tab content - shows published community programs
  Widget _buildStorePrograms(BuildContext context, String searchQuery) {
    final publishedProgramsAsync = ref.watch(publishedProgramsCatalogProvider);

    return publishedProgramsAsync.when(
      loading: () => GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: programMiniAppGridDelegate(context),
        itemCount: 6,
        itemBuilder: (context, index) => const ProgramGridCardSkeleton(),
      ),
      error: (error, stack) => LayoutBuilder(
        builder: (context, constraints) {
          final screenHeight = MediaQuery.of(context).size.height;
          final topPadding = MediaQuery.of(context).padding.top;
          // Header ~58 + Apps row ~50 + Tabs ~48 + bottom nav ~80
          final availableHeight = screenHeight - 236 - topPadding;
          return SizedBox(
            height: availableHeight > 280 ? availableHeight : 280,
            child: Center(
              child: BaseContainer(
                backgroundColor: LibraryTheme.emptyStateOverlay(context),
                borderColor: LibraryTheme.cardBorderAccent(context),
                elevation: BaseContainerElevation.subtle,
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: LibraryTheme.destructive(context),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Failed to load store',
                      style: LibraryTheme.emptyTitle(context),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Pull down to refresh',
                      style: LibraryTheme.emptySubtitle(context),
                    ),
                    const SizedBox(height: 16),
                    base.BaseButton(
                      text: 'Retry',
                      icon: Icons.refresh,
                      onPressed: () => ref
                          .read(publishedProgramsCatalogProvider.notifier)
                          .refreshInBackground(),
                      primaryColor: AppColors.primary,
                      width: 100,
                      height: 36,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      data: (programs) {
        // Filter programs by selected tag
        final byTag = _selectedStoreTag == null
            ? programs
            : programs
                  .where((p) => p.tags.contains(_selectedStoreTag))
                  .toList();
        final q = searchQuery.trim().toLowerCase();
        final filteredPrograms = q.isEmpty
            ? byTag
            : byTag.where((p) {
                return p.name.toLowerCase().contains(q) ||
                    p.description.toLowerCase().contains(q) ||
                    p.authorName.toLowerCase().contains(q) ||
                    p.forkedFromName.toLowerCase().contains(q) ||
                    p.tags.any((t) => t.toLowerCase().contains(q));
              }).toList();

        if (filteredPrograms.isEmpty) {
          final isFiltered = _selectedStoreTag != null;
          return LayoutBuilder(
            builder: (context, constraints) {
              final screenHeight = MediaQuery.of(context).size.height;
              final topPadding = MediaQuery.of(context).padding.top;
              // Header ~58 + Apps row ~50 + Tabs ~48 + bottom nav ~80
              final availableHeight = screenHeight - 236 - topPadding;
              return SizedBox(
                height: availableHeight > 280 ? availableHeight : 280,
                child: Center(
                  child: BaseContainer(
                    backgroundColor: LibraryTheme.emptyStateOverlay(context),
                    borderColor: LibraryTheme.cardBorderAccent(context),
                    elevation: BaseContainerElevation.subtle,
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isFiltered
                              ? Icons.filter_alt_off
                              : Icons.store_outlined,
                          size: 48,
                          color: AppColors.iconGrey.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isFiltered
                              ? 'No ${StoreTags.displayName(_selectedStoreTag!).toLowerCase()} found'
                              : 'No community programs yet',
                          style: LibraryTheme.emptyTitle(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          isFiltered
                              ? 'Try selecting a different filter'
                              : 'Be the first to publish a program!',
                          style: LibraryTheme.emptySubtitle(context),
                        ),
                        if (isFiltered) ...[
                          const SizedBox(height: 16),
                          base.BaseButton(
                            text: 'Show All',
                            icon: Icons.clear_all,
                            onPressed: () =>
                                setState(() => _selectedStoreTag = null),
                            primaryColor: AppColors.primary,
                            width: 110,
                            height: 36,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        }

        final loadingMore = ref.watch(
          storePagingProvider.select((p) => p.loadingMore),
        );
        return Column(
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: programMiniAppGridDelegate(context),
              itemCount: filteredPrograms.length,
              itemBuilder: (context, index) {
                final program = filteredPrograms[index];
                return _buildStoreProgramCard(context, program, index);
              },
            ),
            if (loadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _handlePendingStoreProgram(String programId) async {
    ref.read(pendingStoreProgramIdProvider.notifier).clear();
    if (!mounted) {
      return;
    }
    setState(() => _showLibrary = false);

    Program? program;
    final catalog = ref.read(publishedProgramsCatalogProvider);
    if (catalog case AsyncData<List<Program>>(:final value)) {
      for (final p in value) {
        if (p.id == programId) {
          program = p;
          break;
        }
      }
    }

    if (program == null) {
      try {
        final data = await ref
            .read(programsRepositoryProvider)
            .getProgram(programId);
        program = parseProgramFromMap(data, programId, forListing: true);
      } catch (e) {
        _log.warning('Pending store program load failed: $e');
      }
    }

    if (!mounted) {
      return;
    }
    if (program == null) {
      LocalNotification.showError(
        'This mini-app is unavailable',
        duration: const Duration(seconds: 3),
      );
      return;
    }
    _openStoreInfoSheet(context, program);
  }

  void _openStoreInfoSheet(BuildContext context, Program program) {
    HapticFeedback.mediumImpact();
    final snap = _selectedVersions[program.id];
    final libraryPrograms = ref
        .read(programsNotifierProvider)
        .programsById
        .values;
    final installInfo = resolveProgramStoreInstallInfo(
      storeProgram: program,
      libraryPrograms: libraryPrograms,
      isInstalling: _installingIds.contains(program.id),
    );

    ProgramDetailSheet.show(
      context,
      program: program,
      mode: ProgramGridCardMode.store,
      storeCallbacks: ProgramSheetStoreCallbacks(
        selectedVersionTag: snap?.tag,
        installStatus: installInfo,
        onInstall: () async {
          final confirmed = await _showInstallDialog(context, program);
          if (confirmed == true && context.mounted) {
            await _installProgram(context, program, versionOverride: snap);
          }
        },
        onRemix: () async {
          final allowed = await ref.ensureGenesisCompletedForFeature();
          if (!allowed) {
            return;
          }
          if (!context.mounted) {
            return;
          }
          final confirmed = await _showInstallDialog(
            context,
            program,
            openEditor: true,
          );
          if (confirmed == true && context.mounted) {
            await _installProgram(
              context,
              program,
              openEditor: true,
              versionOverride: snap,
            );
          }
        },
      ),
    );
  }

  /// Build a card for a published community program in the Store tab.
  Widget _buildStoreProgramCard(
    BuildContext context,
    Program program,
    int index,
  ) {
    _storeCardColorIndex[program.id] = index;
    return KeyedSubtree(
      key: _storeCardKeys.putIfAbsent(program.id, GlobalKey.new),
      child: StoreInstallProgress(
        storeProgramId: program.id,
        child: ProgramGridCard(
          program: program,
          mode: ProgramGridCardMode.store,
          colorIndex: index,
          onTap: () => _openStoreInfoSheet(context, program),
          onLongPress: () => _openStoreInfoSheet(context, program),
        ),
      ),
    ).animate().fadeIn(duration: 250.ms, curve: Curves.easeOut);
  }

  /// Show install confirmation dialog
  Future<bool?> _showInstallDialog(
    BuildContext context,
    Program program, {
    bool openEditor = false,
  }) {
    final Color accent = ProgramTheme.accentFallback(program.color);

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LibraryTheme.dialogBackground(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: accent, width: 2),
        ),
        title: Row(
          children: [
            ProgramAuthorArtwork(program: program, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                program.name,
                style: LibraryTheme.gridCardTitle(context)
                    .copyWith(fontSize: 12),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Text(
          openEditor
              ? 'Add this program to your library and open the editor to customize it?'
              : 'Add this program to your library?',
          style: LibraryTheme.dialogBody(context).copyWith(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: LibraryTheme.dialogBody(context)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Add to Library',
              style: LibraryTheme.dialogBody(context)
                  .copyWith(fontWeight: FontWeight.bold, color: accent),
            ),
          ),
        ],
      ),
    );
  }

  /// Show a dialog to rename a program before installation if a conflict exists
  Future<String?> _showRenameDialog(
    BuildContext context,
    String initialName,
  ) async {
    final controller = TextEditingController(text: initialName);
    String? currentError;

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: LibraryTheme.dialogBackground(context),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.primary, width: 2),
          ),
          title: Text(
            'Name Conflict',
            style: LibraryTheme.dialogTitle(context).copyWith(fontSize: 14),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'An app named "$initialName" already exists. Please choose a different name:',
                style: AppTypography.input(context, fontSize: 13),
              ),
              const SizedBox(height: 16),
              // The candy field used everywhere else.
              BaseInput(
                controller: controller,
                autofocus: true,
                labelText: 'New Name',
                errorText: currentError,
                onChanged: (val) {
                  if (currentError != null) {
                    setState(() => currentError = null);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: Text('Cancel', style: AppTypography.body(context)),
            ),
            TextButton(
              onPressed: () {
                final newName = controller.text.trim();
                if (newName.isEmpty) {
                  setState(() => currentError = 'Name cannot be empty');
                  return;
                }
                final isDuplicate = ref
                    .read(programsNotifierProvider.notifier)
                    .isNameDuplicate(newName);
                if (isDuplicate) {
                  setState(
                    () => currentError =
                        'This name is also taken in your library!',
                  );
                  return;
                }
                Navigator.of(ctx).pop(newName);
              },
              child: Text(
                'Rename & Install',
                style: AppTypography.body(context).copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _installProgram(
    BuildContext context,
    Program storeProgram, {
    bool openEditor = false,
    VersionSnapshot? versionOverride,
  }) async {
    // Show installing progress on the store card.
    setState(() => _installingIds.add(storeProgram.id));
    final installs = ref.read(storeInstallProvider.notifier);
    Program? installed;
    try {
      installed = await _doInstallProgram(
        context,
        storeProgram,
        openEditor: openEditor,
        versionOverride: versionOverride,
      );
    } finally {
      if (mounted) {
        setState(() => _installingIds.remove(storeProgram.id));
      }
      if (installed == null || openEditor) {
        installs.clear(storeProgram.id);
      }
    }
    if (installed != null && !openEditor && mounted) {
      await _landInLibrary(storeProgram, installed);
    }
  }

  /// Done: the card shows its check, lifts out of the store and flies into
  /// the Library tab, which bounces; Library then points the app out.
  Future<void> _landInLibrary(Program storeProgram, Program installed) async {
    HapticFeedback.mediumImpact();
    await Future<void>.delayed(_installDoneHold);
    if (!mounted) {
      return;
    }
    final from = _onScreenRect(_storeCardKeys[storeProgram.id]);
    final to = _libraryTabRect();
    final card = ProgramGridCard(
      program: storeProgram,
      mode: ProgramGridCardMode.store,
      colorIndex: _storeCardColorIndex[storeProgram.id] ?? 0,
    );
    // The grid closes the gap while the card is in the air.
    ref
        .read(publishedProgramsCatalogProvider.notifier)
        .removeProgram(storeProgram.id);
    ref.read(storeInstallProvider.notifier).clear(storeProgram.id);
    _storeCardKeys.remove(storeProgram.id);
    if (from != null && to != null) {
      await StoreInstallFlight.fly(
        context: context,
        from: from,
        to: to,
        card: card,
      );
    }
    if (!mounted) {
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _libraryTabBump++);
    ref.read(recentlyInstalledProgramProvider.notifier).set(installed.id);
  }

  /// [key]'s widget in global coordinates, when any of it is on screen.
  Rect? _onScreenRect(GlobalKey? key) {
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) {
      return null;
    }
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    return rect.overlaps(screen) ? rect : null;
  }

  /// The Library half of the Library / Store switch.
  Rect? _libraryTabRect() {
    final row = _onScreenRect(
      ref.read(coachMarkKeysProvider).miniAppsTabsRowKey,
    );
    if (row == null) {
      return null;
    }
    return Rect.fromLTWH(row.left, row.top, row.width / 2, row.height);
  }

  void _clearNewAppHighlightSoon() {
    if (ref.read(recentlyInstalledProgramProvider) == null) {
      return;
    }
    Future<void>.delayed(_newAppHighlight, () {
      if (mounted) {
        ref.read(recentlyInstalledProgramProvider.notifier).clear();
      }
    });
  }

  /// The installed copy, or null when the user cancelled or it failed.
  Future<Program?> _doInstallProgram(
    BuildContext context,
    Program storeProgram, {
    bool openEditor = false,
    VersionSnapshot? versionOverride,
  }) async {
    final installs = ref.read(storeInstallProvider.notifier);
    String finalName = storeProgram.name;

    // Check for duplicate name
    final notifier = ref.read(programsNotifierProvider.notifier);
    if (notifier.isNameDuplicate(finalName)) {
      final newName = await _showRenameDialog(context, finalName);
      if (newName == null) {
        return null; // User cancelled rename
      }
      finalName = newName;
    }

    final uid = ref.read(userIdProvider);
    if (uid == null || uid.isEmpty) {
      if (context.mounted) {
        LocalNotification.showError(
          'Cannot install: not signed in.',
          duration: const Duration(seconds: 4),
        );
      }
      return null;
    }

    Program? installedToSave;
    try {
      _log.info(
        'Installing store program via download API id=${storeProgram.id}',
      );
      installs.set(storeProgram.id, StoreInstallStage.adding);
      var row = await ref
          .read(programsRepositoryProvider)
          .downloadProgram(storeProgram.id);

      final serverId = resolveProgramIdFromApiResponse(
        row,
        fallback: (row['id'] ?? '').toString(),
      );
      if (serverId.isEmpty) {
        throw Exception('Download response missing program id');
      }

      if (finalName != storeProgram.name) {
        row = await ref.read(programsRepositoryProvider).patchProgram(
          serverId,
          {'name': finalName},
        );
      }

      installedToSave = parseProgramFromMap(row, serverId).copyWith(
        name: finalName,
        forkedFromId: storeProgram.id,
        forkedFromVersion:
            versionOverride?.tag ??
            row['forkedFromVersion']?.toString() ??
            storeProgram.version,
        published: false,
        publishStatus: '',
        autoUpdate: false,
      );

      _log.info('Installed program from store (id=$serverId, nodes copied).');
      notifier.addProgram(installedToSave);
      installs.set(storeProgram.id, StoreInstallStage.fetchingSteps);
      try {
        await ref
            .read(programNodesNotifierProvider.notifier)
            .syncFromRemote(serverId);
      } catch (syncErr) {
        _log.warning('Post-install node sync failed (non-fatal): $syncErr');
      }
      installs.set(storeProgram.id, StoreInstallStage.done);
    } catch (e) {
      _log.severe('Failed to install program from store: $e');
      if (context.mounted) {
        LocalNotification.showError(
          'Install failed: could not save to cloud. Please try again.',
          duration: const Duration(seconds: 5),
        );
      }
      return null;
    }

    if (openEditor && context.mounted) {
      context.push(RouteConstants.getProgramEditorRoute(installedToSave.id));
    }
    return installedToSave;
  }

  Widget _buildEmbeddedPrograms(BuildContext context, String searchQuery) {
    // Programs catalog + pending-request FCM bridge (no polling)
    ref.watch(programsSessionHostProvider);

    // Refresh the catalog when the page opens. The search text is filtered
    // locally below (name, description, author, forked-from); keying this on
    // the query refetched per keystroke and replaced the shared catalog with
    // name-only matches, so author and description matches were lost.
    ref.watch(programsCatalogSearchProvider(''));
    final programs = ref.watch(programsSortedProvider);
    final isProgramsLoading = ref.watch(
      programsNotifierProvider.select((s) => s.isLoading),
    );
    final programsLastError = ref.watch(
      programsNotifierProvider.select((s) => s.lastError),
    );
    final pendingRequests = ref.watch(pendingProgramsNotifierProvider);
    // Removed redundant catalogLoader (search provider handles initial load)

    // Check hydration for each program
    final hydrationStates = [
      // Hydration removed; editor owns project materialization
    ];
    final isHydrating =
        isProgramsLoading || hydrationStates.any((s) => s.isLoading);

    // The app just installed from the store, pointed out once.
    final newAppId = ref.watch(recentlyInstalledProgramProvider);

    // Keep Store catalog warm so fork update badges can compare versions.
    ref.watch(publishedProgramsCatalogProvider);

    // Searching: the server's matches across every page (the loaded apps
    // stand in until they arrive), then the same local filter.
    final searchSource = _settledSearch.isEmpty || searchQuery.isEmpty
        ? programs
        : ref.watch(ownProgramsSearchProvider(_settledSearch)).value ??
              programs;
    final filteredPrograms = searchQuery.isEmpty
        ? programs
        : searchSource.where((p) {
            final query = searchQuery.toLowerCase();
            return p.name.toLowerCase().contains(query) ||
                p.description.toLowerCase().contains(query) ||
                p.authorName.toLowerCase().contains(query) ||
                p.forkedFromName.toLowerCase().contains(query);
          }).toList();

    // ── Auto-clean stale pending cards ───────────────────────────────────────
    // If user arrives on the library page AFTER the program was already
    // created before the user opened Library, cross-check pending cards against
    // the programs list and auto-dismiss matching ones.
    if (pendingRequests.isNotEmpty && programs.isNotEmpty) {
      final notifier = ref.read(pendingProgramsNotifierProvider.notifier);
      for (final req in pendingRequests) {
        if (req.isPending && req.programId.isNotEmpty) {
          final alreadyInLibrary = programs.any((p) => p.id == req.programId);
          if (alreadyInLibrary) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              notifier.markDoneByProgramId(req.programId);
            });
          }
        }
      }
    }
    // ─────────────────────────────────────────────────────────────────────────

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Pending program creation cards (AI-building)
        if (pendingRequests.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...pendingRequests.map((req) => _PendingProgramCard(req: req)),
          const SizedBox(height: 8),
        ],

        // Error state - only show if we have programs or are loading
        // Don't show error when displaying empty state
        if ((programsLastError != null) &&
            (filteredPrograms.isNotEmpty || isHydrating)) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: ProgramTheme.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: ProgramTheme.warning.withValues(alpha: 1.0),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: ProgramTheme.warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Syncing with server...',
                    style: AppTypography.caption(context).copyWith(
                      fontSize: 11,
                      color: AppColors.textPrimary(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Programs grid
        if (isHydrating)
          // Loading state
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: programMiniAppGridDelegate(context),
            itemCount: 6,
            itemBuilder: (context, index) => const ProgramGridCardSkeleton(),
          )
        else if (filteredPrograms.isEmpty && searchQuery.isNotEmpty)
          // No search results
          LayoutBuilder(
            builder: (context, constraints) {
              final screenHeight = MediaQuery.of(context).size.height;
              final topPadding = MediaQuery.of(context).padding.top;
              // Header ~58 + Apps row ~50 + Tabs ~48 + bottom nav ~80
              final availableHeight = screenHeight - 236 - topPadding;
              return SizedBox(
                height: availableHeight > 280 ? availableHeight : 280,
                child: Center(
                  child: BaseContainer(
                    backgroundColor: LibraryTheme.emptyStateOverlay(context),
                    borderColor: LibraryTheme.cardBorderAccent(context),
                    elevation: BaseContainerElevation.subtle,
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.search_off,
                          size: 48,
                          color: AppColors.iconGrey.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No programs found',
                          style: LibraryTheme.emptyTitle(context),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Try a different search term',
                          style: LibraryTheme.emptySubtitle(context),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          )
        else if (filteredPrograms.isEmpty)
          // Empty state
          LayoutBuilder(
            builder: (context, constraints) {
              final screenHeight = MediaQuery.of(context).size.height;
              final topPadding = MediaQuery.of(context).padding.top;
              // Header ~58 + Apps row ~50 + Tabs ~48 + bottom nav ~80
              final availableHeight = screenHeight - 236 - topPadding;
              return SizedBox(
                height: availableHeight > 280 ? availableHeight : 280,
                child: Center(
                  child: BaseContainer(
                    backgroundColor: LibraryTheme.emptyStateOverlay(context),
                    borderColor: LibraryTheme.cardBorderAccent(context),
                    elevation: BaseContainerElevation.subtle,
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.apps_outlined,
                          size: 56,
                          color: AppColors.primary.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No apps yet',
                          style: LibraryTheme.sectionHeader(context)
                              .copyWith(fontSize: 16),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Tap + to create one',
                          style: LibraryTheme.emptySubtitle(context)
                              .copyWith(fontSize: 13),
                        ),
                        const SizedBox(height: 24),
                        base.BaseButton(
                          text: 'Create',
                          icon: Icons.add,
                          onPressed: () => _createNewProgram(context),
                          primaryColor: AppColors.primary,
                          width: 120,
                          height: 40,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ).animate().fadeIn(duration: 300.ms)
        else
          // Programs grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: programMiniAppGridDelegate(context),
            itemCount: filteredPrograms.length,
            itemBuilder: (context, index) {
              final program = filteredPrograms[index];
              final latestStoreVersion = _latestStoreVersionFor(program);
              final card = ProgramLibraryGridCard(
                colorIndex: index,
                program: program,
                latestStoreVersion: latestStoreVersion,
                onDelete: () => _deleteProgram(context, program),
              );
              return program.id == newAppId ? NewAppGlow(child: card) : card;
            },
          ),
        if (searchQuery.isEmpty &&
            ref.watch(ownProgramsPagerProvider.select((p) => p.loadingMore)))
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Latest published Store version for a forked library copy, if known.
  String? _latestStoreVersionFor(Program program) {
    final storeId = program.forkedFromId;
    if (storeId == null || storeId.isEmpty) {
      return null;
    }
    final catalog = ref.read(publishedProgramsCatalogProvider);
    if (catalog case AsyncData<List<Program>>(:final value)) {
      for (final storeProgram in value) {
        if (storeProgram.id == storeId) {
          return storeProgram.version;
        }
      }
    }
    return null;
  }

  /// Rebuilds the installed-by-store-id index from current library programs.
  /// Called whenever the programs notifier updates.
  void _rebuildInstalledIndex(Map<String, Program> programsById) {
    final owned = <String>{};
    for (final p in programsById.values) {
      if (p.forkedFromId == null && p.published) {
        owned.add(p.id);
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _ownedPublishedIds
        ..clear()
        ..addAll(owned);
    });
  }

  void _createNewProgram(BuildContext context) async {
    final allowed = await ref.ensureGenesisCompletedForFeature();
    if (!allowed) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    // Signal that the create modal is open so the search input hides.
    ref.read(libraryCreatingProgramProvider.notifier).setCreating(true);

    // Show the creation modal first
    final created = await ProgramCreationModal.show(context);

    // Modal closed — restore search input.
    ref.read(libraryCreatingProgramProvider.notifier).setCreating(false);

    // User cancelled
    if (created == null) {
      return;
    }
    final program = created.program;

    var programToSave = program;
    try {
      final uid = ref.read(userIdProvider);
      if (uid != null && uid.isNotEmpty) {
        final cloud = ref.read(programsCloudServiceProvider);
        _log.info('Creating program via REST for user=$uid id=${program.id}');
        final created = await cloud.createProgram({
          'id': program.id,
          'userId': uid,
          'name': program.name,
          'description': program.description,
          'icon': program.icon,
          'color': "0x${program.color.toRadixString(16).padLeft(8, '0')}",
          'active': program.active,
          'favorite': false,
          'published': false,
          'version': program.version,
          if (program.flnodesProject.isNotEmpty)
            'flnodesProject': jsonEncode(
              MiniAppNodeSecrets.stripProject(program.flnodesProject),
            ),
          'originalAuthorId': uid,
        });
        final serverId = resolveProgramIdFromApiResponse(
          created,
          fallback: program.id,
        );
        if (serverId != program.id) {
          _log.info('Program id adopted from API: ${program.id} → $serverId');
          programToSave = program.copyWith(id: serverId);
        }
        // The create response carries the author fields the list has
        // (avatar, id, version, genesis) — same parser as the catalog.
        final apiAvatar = (created['authorAvatar'] ?? '').toString().trim();
        if (apiAvatar.isNotEmpty) {
          final parsed = parseProgramFromMap(created, serverId);
          programToSave = programToSave.copyWith(
            authorAvatar: parsed.authorAvatar,
            authorAvatarId: parsed.authorAvatarId,
            authorAvatarVersion: parsed.authorAvatarVersion,
            authorAvatarCacheKey: parsed.authorAvatarCacheKey,
            authorIsGenesisCompleted: parsed.authorIsGenesisCompleted,
            authorGenesisOnboardingStep: parsed.authorGenesisOnboardingStep,
          );
        }
        _log.info('Program document created successfully (id=$serverId).');
      }
    } catch (e) {
      _log.severe('Failed to create program document: $e');
      // Continue locally; editor will attempt to ensure later
    }

    // The server list carries the author's avatar; the local copy did not,
    // so the new card showed the embryo until the next refresh.
    // Fallback when the response had no author fields: the happy-bust pose
    // (what the server's authorAvatar is), not the full-body profile image.
    final me = ref.read(profileProvider).value;
    if (programToSave.authorAvatar.trim().isEmpty && me != null) {
      final poses = ref.read(avatarPosesProvider).value;
      final images = me.avatarImages;
      final avatarId = poses?.avatarId.isNotEmpty == true
          ? poses!.avatarId
          : (images?.avatarId ?? '');
      programToSave = programToSave.copyWith(
        authorAvatar:
            poses?.happyBustMediumUrl ?? images?.avatars?.resolvedMedium ?? '',
        authorAvatarId: avatarId.isEmpty ? null : avatarId,
        authorAvatarVersion: poses?.avatarVersion ?? images?.avatarVersion,
        // The key of whichever picture is used: the happy-bust pose, or the
        // full-body fallback.
        authorAvatarCacheKey: poses?.happyBustMediumUrl != null
            ? poses?.happyBustCacheKey
            : images?.cacheKey,
        authorIsGenesisCompleted: me.isGenesisCompleted,
        authorGenesisOnboardingStep: me.genesisOnboardingStep ?? 0,
      );
    }
    ref.read(programsNotifierProvider.notifier).addProgram(programToSave);

    // Keyed by the final id so the editor adds the Quick steps on open.
    final quickPlan = created.quickPlan;
    if (quickPlan != null) {
      ref
          .read(quickBuildPlansProvider.notifier)
          .put(programToSave.id, quickPlan);
    }

    if (context.mounted) {
      context.push(RouteConstants.getProgramEditorRoute(programToSave.id));
    }
  }

  void _deleteProgram(BuildContext context, Program program) {
    final isForked = program.forkedFromId != null;

    // ── Different copy and action depending on ownership ─────────────────────
    // Creator-owned: cascade delete via cloud function (blocks installed copies)
    // Installed copy: simple local + API delete (only affects this copy)
    final String dialogTitle = isForked
        ? 'Remove from Library'
        : 'Delete Program';
    final String dialogBody = isForked
        ? 'Remove "${program.name}" from your library?\n\nThe original app remains in the Store — you can reinstall it any time.'
        : 'Delete "${program.name}" permanently?\n\nThis removes it from the Store (if published) and notifies users who installed it that it is unavailable.';
    final Color accentColor = isForked
        ? LibraryTheme.actionOrange(context)
        : LibraryTheme.destructive(context);
    final String confirmLabel = isForked ? 'Remove' : 'Delete';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LibraryTheme.dialogBackground(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: accentColor, width: 2),
        ),
        title: Row(
          children: [
            Icon(
              isForked ? Icons.remove_circle_outline : Icons.warning,
              color: accentColor,
              size: 24,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                dialogTitle,
                style: LibraryTheme.dialogTitle(context).copyWith(fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Text(
          dialogBody,
          style: LibraryTheme.dialogBody(context)
              .copyWith(fontSize: 12, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: LibraryTheme.dialogBody(context)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();

              if (isForked) {
                // ── Installer removing their own copy ─────────────────────
                // Simple delete — no cascade needed
                try {
                  final publishService = ref.read(
                    programsPublishServiceProvider,
                  );
                  await publishService.deleteProgram(programId: program.id);
                  _log.info('Installed copy ${program.id} removed from cloud');
                } catch (e) {
                  _log.warning('Failed to remove installed copy remotely: $e');
                }
                ref
                    .read(programsNotifierProvider.notifier)
                    .removeProgram(program.id);
                final storeId = program.forkedFromId;
                if (storeId != null && storeId.isNotEmpty) {
                  unawaited(
                    ref
                        .read(publishedProgramsCatalogProvider.notifier)
                        .refreshInBackground(),
                  );
                }
              } else {
                // ── Creator deleting their own program ────────────────────
                // Use cascade-aware backend function (blocks all forked copies
                // and removes graph nodes/connections server-side)
                bool deletedFromRemote = false;
                try {
                  final publishService = ref.read(
                    programsPublishServiceProvider,
                  );
                  await publishService.deleteProgram(programId: program.id);
                  deletedFromRemote = true;
                  _log.info(
                    'Program ${program.id} deleted via cascade function',
                  );
                } catch (e) {
                  _log.severe(
                    'Cascade delete failed for ${program.id}: $e — falling back to direct delete',
                  );
                  try {
                    final publishService = ref.read(
                      programsPublishServiceProvider,
                    );
                    await publishService.deleteProgram(programId: program.id);
                    deletedFromRemote = true;
                  } catch (e2) {
                    _log.severe('Fallback delete also failed: $e2');
                  }
                }

                if (deletedFromRemote ||
                    !ref.read(programsNotifierProvider).isLoading) {
                  ref
                      .read(programsNotifierProvider.notifier)
                      .removeProgram(program.id);
                  _log.info('Program ${program.id} removed locally');
                }
              }
            },
            child: Text(
              confirmLabel,
              style: LibraryTheme.dialogBody(context)
                  .copyWith(color: accentColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

/// Builds a disabled "building" card for an in-flight program creation request.
class _PendingProgramCard extends ConsumerStatefulWidget {
  final PendingProgramRequest req;
  const _PendingProgramCard({required this.req});

  @override
  ConsumerState<_PendingProgramCard> createState() =>
      _PendingProgramCardState();
}

class _PendingProgramCardState extends ConsumerState<_PendingProgramCard> {
  @override
  Widget build(BuildContext context) {
    final req = widget.req;
    final isDone = req.isDone;
    final isError = req.isError;

    final borderColor = isError
        ? LibraryTheme.destructive(context).withValues(alpha: 0.6)
        : isDone
        ? ProgramTheme.success
        : AppColors.primary.withValues(alpha: 0.6);
    final bgColor = LibraryTheme.emptyStateOverlay(context);

    final statusLabel = isError
        ? 'Failed'
        : isDone
        ? 'Ready!'
        : 'Building…';
    final statusColor = isError
        ? LibraryTheme.destructive(context)
        : isDone
        ? ProgramTheme.success
        : AppColors.primary;

    final displayDesc = req.payload.length > 80
        ? '${req.payload.substring(0, 80)}…'
        : req.payload;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: isError
                ? Icon(
                    Icons.error_outline,
                    color: LibraryTheme.destructive(context),
                    size: 28,
                  )
                : isDone
                ? const Icon(
                    Icons.check_circle_outline,
                    color: ProgramTheme.success,
                    size: 28,
                  ).animate().scale(duration: 400.ms, curve: Curves.easeOutBack)
                : const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        valueColor: AlwaysStoppedAnimation(AppColors.primary),
                      ),
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      statusLabel,
                      style: AppTypography.statLabel(
                        context,
                        fontSize: 11,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (!isDone && !isError)
                      Text(
                        'Noa is creating your App',
                        style: AppTypography.caption(context)
                            .copyWith(fontSize: 10),
                      ),
                    if (isDone)
                      Text(
                        'Program added to library',
                        style: AppTypography.caption(context).copyWith(
                          fontSize: 10,
                          color: ProgramTheme.success.withValues(alpha: 0.8),
                        ),
                      ),
                    if (isError)
                      Text(
                        'Program creation failed',
                        style: AppTypography.caption(context).copyWith(
                          fontSize: 10,
                          color: LibraryTheme.destructive(context)
                              .withValues(alpha: 0.8),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  displayDesc,
                  style: AppTypography.caption(context)
                      .copyWith(fontSize: 11, fontStyle: FontStyle.italic),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 300.ms);
  }
}

/// Fades the list toward both screen edges: solid between the Library /
/// Store tabs ([solidFrom] from the top) and a little above the bottom bar
/// ([solidUntil] + [bottomFadeLead] up from the bottom), then fading on a
/// curve so rows are almost invisible behind the logo and the bottom bar.
class _EdgeFade extends StatelessWidget {
  const _EdgeFade({
    required this.solidFrom,
    required this.solidUntil,
    required this.child,
  });

  /// How far above the bottom bar the fade starts (about one row).
  static const double bottomFadeLead = 56;

  /// Positions along each fade, 0 = screen edge, 1 = solid. Opacity is the
  /// cube, so it stays low behind the chrome and rises near the list.
  static const List<double> _samples = [0, 0.25, 0.5, 0.7, 0.85, 1];

  final double solidFrom;
  final double solidUntil;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) {
        final h = bounds.height;
        if (h <= 0) {
          return const LinearGradient(
            colors: [Color(0xFF000000), Color(0xFF000000)],
          ).createShader(bounds);
        }
        // Kept in order on very short screens (keyboard up).
        final fadeInEnd = (solidFrom / h).clamp(0.0, 1.0);
        final fadeOutStart = math.max(
          fadeInEnd,
          ((h - solidUntil - bottomFadeLead) / h).clamp(0.0, 1.0),
        );
        final colors = <Color>[];
        final stops = <double>[];
        for (final t in _samples) {
          colors.add(_alpha(t));
          stops.add(t * fadeInEnd);
        }
        for (final t in _samples.reversed) {
          colors.add(_alpha(t));
          stops.add(fadeOutStart + (1 - t) * (1 - fadeOutStart));
        }
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: stops,
        ).createShader(bounds);
      },
      child: child,
    );
  }

  static Color _alpha(double t) =>
      const Color(0xFF000000).withValues(alpha: t * t * t);
}
