import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/navigation/play_media_listener.dart';
import 'package:noa/features/programs/catalog/graph_validation_issue.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/features/programs/constants/node_save_as_defaults.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/guided/guided_error_helper.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/ui/pages/guided_node_detail_screen.dart';
import 'package:noa/features/programs/guided/guided_node_panel.dart';
import 'package:noa/features/programs/guided/widgets/guided_flow_view.dart';
import 'package:noa/features/programs/guided/services/node_validation_service.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/ai_suggestions_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/quick_build_plans_provider.dart';
import 'package:noa/features/programs/services/program_record_ensurer.dart';
import 'package:noa/features/programs/services/graph_auto_wire_service.dart';
import 'package:noa/features/programs/services/program_editor_session.dart';
import 'package:noa/features/programs/services/program_run_preparer.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/services/program_run_reporter.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

final _log = Logger('GuidedProgramEditor');

class GuidedProgramEditor extends ConsumerStatefulWidget {
  final Program program;

  const GuidedProgramEditor({super.key, required this.program});

  @override
  ConsumerState<GuidedProgramEditor> createState() =>
      _GuidedProgramEditorState();
}

class _GuidedProgramEditorState extends ConsumerState<GuidedProgramEditor>
    with TickerProviderStateMixin {
  // ── State ────────────────────────────────────────────────────────────────
  bool _isNodePanelOpen = false;

  /// Steps or Flow; the last pick is kept on this phone.
  GuidedEditorView _view = GuidedEditorView.fromStored(
    AppStorage.isReady
        ? AppStorage.instance.getString(StorageKeys.miniAppEditorView)
        : null,
  );

  void _setView(GuidedEditorView view) {
    if (view == _view) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _view = view);
    if (AppStorage.isReady) {
      unawaited(
        AppStorage.instance.setString(StorageKeys.miniAppEditorView, view.name),
      );
    }
  }

  bool _initialAutoFillDone = false;
  bool _suppressAutoFillListener = false;
  Map<String, NodeValidationResult> _validationCache = {};

  final Set<String> _dirtyNodeIds = {};

  void _markDirtySaving(
    String key, {
    Duration duration = const Duration(milliseconds: 2500),
  }) {
    setState(() => _dirtyNodeIds.add(key));
    Future.delayed(duration, () {
      if (mounted) {
        setState(() => _dirtyNodeIds.remove(key));
      }
    });
  }

  /// IDs of nodes that errored during the last execution run.
  final Set<String> _erroredNodeIds = {};

  /// Auto-reset execution success flash (green border) timer per node.
  final Map<String, Timer> _successFlashTimers = {};

  /// Set of node IDs currently showing the success (green) flash.
  final Set<String> _successFlashNodeIds = {};

  /// The first invalid node the pre-flight scroll should jump to.
  String? _preflightHighlightNodeId;

  final ScrollController _scrollController = ScrollController();

  late AnimationController _panelAnimController;

  /// Cached for safe reads after [WidgetRef] is invalid.
  ProviderContainer? _providerContainer;

  ProviderSubscription<SimpleGraph>? _graphSubscription;

  /// Set when leaving via back / PopScope so [dispose] skips duplicate work.
  bool _executionCacheCleared = false;

  void _clearExecutionCacheOnExit() {
    if (_executionCacheCleared) {
      return;
    }
    _executionCacheCleared = true;
    ProgramEditorSession.clearExecutionCache(ref);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _providerContainer ??= ProviderScope.containerOf(context, listen: false);
  }

  @override
  void initState() {
    super.initState();
    _panelAnimController = AnimationController(
      duration: const Duration(milliseconds: 320),
      vsync: this,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final resolvedId = await ensureProgramRecordOnServer(
          program: widget.program,
          userId: ref.read(appStateManagerProvider).userId,
          cloud: ref.read(programsCloudServiceProvider),
          programsNotifier: ref.read(programsNotifierProvider.notifier),
        );
        if (!mounted) {
          return;
        }
        if (resolvedId != widget.program.id) {
          // The editor for the server id adds the Quick steps instead.
          final plans = ref.read(quickBuildPlansProvider.notifier);
          final plan = plans.take(widget.program.id);
          if (plan != null) {
            plans.put(resolvedId, plan);
          }
          context.go(RouteConstants.getProgramEditorRoute(resolvedId));
          return;
        }
      } catch (e) {
        _log.warning('Could not ensure program on server: $e');
      }
      if (mounted) {
        await _applyQuickPlan();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      // Fresh session — drop stale run outputs from another app or prior visit.
      ProgramEditorSession.clearExecutionCache(ref);
    });

    // E1: Hydration-time validation — run immediately after first build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref
          .read(simpleGraphNotifierProvider(widget.program.id).notifier)
          .repairLegacyNodeTypes();
      _rebuildValidationCache();
    });

    // Register the graph change listener ONCE here (not inside build) so it
    // doesn't accumulate a new subscription on every rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _graphSubscription?.close();
      _graphSubscription = ref.listenManual<SimpleGraph>(
        simpleGraphProvider(widget.program.id),
        (prev, next) {
          if (!mounted) {
            return;
          }
          // Skip when graph auto-wire is writing node updates.
          if (_suppressAutoFillListener) {
            return;
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) {
              return;
            }
            _rebuildValidationCache();
            // Only re-evaluate auto-wires when the topological order changed
            // due to a real user action (add / remove / reorder), not from
            // our own updateNode writes.
            if (prev != null &&
                prev.topologicalOrder.isNotEmpty &&
                !_listsEqual(prev.topologicalOrder, next.topologicalOrder)) {
              _runGraphAutoWire();
            }
          });
        },
        fireImmediately: false,
      );
    });
  }

  @override
  void dispose() {
    _graphSubscription?.close();
    _graphSubscription = null;

    // Drop in-memory executor maps only — do not mutate watched providers here
    // (that notifies defunct editor widgets and throws during unmount).
    if (!_executionCacheCleared) {
      _providerContainer?.read(simpleProgramExecutorProvider).clearSession();
    }
    _panelAnimController.dispose();
    _scrollController.dispose();
    for (final t in _successFlashTimers.values) {
      t.cancel();
    }
    super.dispose();
  }

  // ── Validation cache ─────────────────────────────────────────────────────

  void _rebuildValidationCache() {
    if (!mounted) {
      return;
    }
    final container = _providerContainer;
    if (container == null) {
      return;
    }
    final graph = container.read(simpleGraphProvider(widget.program.id));
    final results = NodeValidationService.validateAll(graph.nodes);
    if (!mounted) {
      return;
    }
    setState(() {
      _validationCache = results;
    });
    _log.fine(
      'Validation cache rebuilt: ${results.length} nodes, '
      '${results.values.where((r) => !r.isValid).length} invalid',
    );
  }

  // ── Execution ─────────────────────────────────────────────────────────────

  /// E4: Pre-flight validation guard + Bluetooth check.
  Future<void> _onRunPressed() async {
    final graph = ref.read(simpleGraphProvider(widget.program.id));
    final programName = widget.program.name;

    // Rebuild cache with latest graph state
    final cache = NodeValidationService.validateAll(graph.nodes);
    final firstInvalid = NodeValidationService.firstInvalid(graph);

    if (firstInvalid != null) {
      // Block execution — scroll to first invalid node and pulse it
      setState(() {
        _validationCache = cache;
        _preflightHighlightNodeId = firstInvalid.id;
        _erroredNodeIds.add(firstInvalid.id);
      });
      HapticFeedback.mediumImpact();
      _scrollToNode(firstInvalid.id, graph);

      if (mounted) {
        LocalNotification.showError(
          GuidedUiStrings.fixHighlightedStepsWithReason(
            '$programName — open the highlighted step and fill required fields.',
          ),
          duration: const Duration(seconds: 4),
        );
      }
      return;
    }

    final preparer = ref.read(programRunPreparerProvider);
    final graphIssues = await preparer.prepareGraph(widget.program.id);

    if (graphIssues.isNotEmpty) {
      final GraphValidationIssue first = graphIssues.first;
      setState(() {
        _validationCache = cache;
        _preflightHighlightNodeId = first.nodeId;
        if (first.nodeId.isNotEmpty) {
          _erroredNodeIds.add(first.nodeId);
        }
      });
      HapticFeedback.mediumImpact();
      _scrollToNode(first.nodeId, graph);
      if (mounted) {
        LocalNotification.showError(
          GuidedUiStrings.fixHighlightedStepsWithReason(first.displayMessage),
          duration: const Duration(seconds: 5),
        );
      }
      return;
    }

    setState(() {
      _validationCache = cache;
      _preflightHighlightNodeId = null;
      _erroredNodeIds.clear();
    });

    HapticFeedback.mediumImpact();

    ref.read(simpleExecutionResultsProvider.notifier).clearAll();

    final result = await preparer.executeFull(
      widget.program.id,
      showErrorNotification: false,
      trigger: ProgramRunTrigger.editor,
    );
    if (!mounted) {
      return;
    }
    if (result.isFailure) {
      _handleRunFailure(result, graph, programName);
      return;
    }
    if (!result.ok) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _log.info('[AutoFill] Post-run re-autofill triggered.');
        _runGraphAutoWire();
      }
    });
  }

  void _handleRunFailure(
    ProgramRunResult result,
    SimpleGraph graph,
    String programName,
  ) {
    final reason = (result.reason ?? '').trim().isNotEmpty
        ? result.reason!.trim()
        : 'Something went wrong while running.';
    final nodeId = result.nodeId;
    final hasStep = nodeId != null && nodeId.isNotEmpty;

    if (hasStep) {
      setState(() {
        _preflightHighlightNodeId = nodeId;
        _erroredNodeIds.add(nodeId);
      });
      _scrollToNode(nodeId, graph);
      LocalNotification.showError(
        GuidedUiStrings.fixHighlightedStepsWithReason('$programName — $reason'),
        duration: const Duration(seconds: 5),
      );
      return;
    }

    // System failures (e.g. glasses disconnected) — no fake step highlight.
    LocalNotification.showError(
      '$programName: $reason',
      duration: const Duration(seconds: 4),
    );
  }

  void _onStopPressed() {
    ref.read(simpleExecutionStateNotifierProvider.notifier).stopExecution();
    HapticFeedback.mediumImpact();
  }

  void _scrollToNode(String nodeId, SimpleGraph graph) {
    final order = graph.topologicalOrder;
    final index = order.indexOf(nodeId);
    if (index < 0 || !_scrollController.hasClients) {
      return;
    }
    // Each node row is ~100px tall; account for header spacer
    _scrollController.animateTo(
      index * 104.0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  // ── Node operations ───────────────────────────────────────────────────────

  /// Adds the steps a new app was made with in Quick mode, once.
  Future<void> _applyQuickPlan() async {
    final plan = ref
        .read(quickBuildPlansProvider.notifier)
        .take(widget.program.id);
    if (plan == null) {
      return;
    }
    final graph = ref.read(simpleGraphProvider(widget.program.id));
    if (graph.nodes.any((n) => !n.isSuggestion)) {
      return;
    }
    for (final step in plan.steps) {
      if (!mounted) {
        return;
      }
      await _onAddNode(
        step.paletteType,
        step.paletteType,
        extraConfig: step.config,
      );
    }
  }

  Future<void> _onAddNode(
    String paletteType,
    String label, {
    Map<String, dynamic> extraConfig = const {},
  }) async {
    try {
      final picked = _resolveNodeAddition(paletteType);
      final resolved = (
        actualType: picked.actualType,
        config: {...picked.config, ...extraConfig},
      );

      final baseName =
          NodeDisplayRegistry.getNodeInfo(paletteType)?.displayName ?? label;
      final uniqueName = _uniqueNodeLabel(
        resolved.actualType,
        resolved.config,
        baseName,
      );

      // Auto-namespace the output key when this is a duplicate node type.
      // e.g. 2nd Noa AI writes to 'noa_result_2' so downstream nodes can
      // independently reference either result. First instance keeps the
      // default key (no saveAs set) to preserve backwards compatibility.
      final configWithSaveAs = _withNamespacedSaveAs(
        resolved.actualType,
        resolved.config,
      );

      await ref
          .read(simpleGraphProvider(widget.program.id).notifier)
          .addNode(
            type: resolved.actualType,
            label: uniqueName,
            config: configWithSaveAs,
          );

      // Auto-fill *InputPath fields from the nearest compatible upstream node.
      // Only fills EMPTY fields — never overwrites a value the user set.
      _runGraphAutoWire();

      _rebuildValidationCache();
      // Mark unsaved — auto-clears once the structural write completes.
      _markDirtySaving(
        '__added__',
        duration: const Duration(milliseconds: 1500),
      );
      HapticFeedback.lightImpact();
    } catch (e) {
      _log.warning('Failed to add node: $e');
      if (!mounted) {
        return;
      }
      LocalNotification.showError(GuidedUiStrings.addStepError);
    }
  }

  /// Returns a unique label for a new node with [baseName].
  ///
  /// Counts existing nodes by effective sub-type so Camera, Microphone, and
  /// Display each have their own counter even though they all share the
  /// `deviceControl` backend type.
  String _uniqueNodeLabel(
    String nodeType,
    Map<String, dynamic> config,
    String baseName,
  ) {
    final subtype = _effectiveNodeSubtype(nodeType, config);
    final graph = ref.read(simpleGraphProvider(widget.program.id));
    final sameTypeCount = graph.nodes
        .where((n) => _effectiveNodeSubtype(n.type, n.config) == subtype)
        .length;

    if (sameTypeCount == 0) {
      return baseName;
    }
    return '$baseName ${sameTypeCount + 1}';
  }

  /// Returns a copy of [config] with `saveAs` set to a namespaced output key
  /// when nodes of the same effective sub-type already exist in the graph.
  Map<String, dynamic> _withNamespacedSaveAs(
    String nodeType,
    Map<String, dynamic> config,
  ) {
    final subtype = _effectiveNodeSubtype(nodeType, config);
    final graph = ref.read(simpleGraphProvider(widget.program.id));
    final existingCount = graph.nodes
        .where((n) => _effectiveNodeSubtype(n.type, n.config) == subtype)
        .length;

    final saveAsBase = _defaultSaveAsBase(nodeType);
    if (saveAsBase != null) {
      if (existingCount == 0) {
        final merged = Map<String, dynamic>.from(config);
        merged.putIfAbsent(NodeFieldKeys.saveAs, () => saveAsBase);
        return merged;
      }
      return {
        ...config,
        NodeFieldKeys.saveAs: '${saveAsBase}_${existingCount + 1}',
      };
    }

    // Look up the registry info using the resolved sub-type id so deviceControl
    // sub-types (camera/mic/display) get their actual primaryOutputKey.
    final registryId = _resolveRegistryIdForAutoFill(
      SimpleNode(id: '', type: nodeType, label: '', config: config),
    );
    final info = NodeDisplayRegistry.getNodeInfo(registryId);
    final primaryKey = info?.primaryOutputKey;
    if (primaryKey == null || primaryKey.isEmpty) {
      return config;
    }

    if (existingCount == 0) {
      return config;
    }

    final namespacedKey = '${primaryKey}_${existingCount + 1}';
    return {...config, NodeFieldKeys.saveAs: namespacedKey};
  }

  static String? _defaultSaveAsBase(String nodeType) {
    return switch (nodeType) {
      NodeTypeIds.httpApi || NodeTypeIds.n8n => NodeSaveAsDefaults.apiResponse,
      NodeTypeIds.openclaw => NodeSaveAsDefaults.openclawResult,
      NodeTypeIds.noaAi => NodeSaveAsDefaults.noaResult,
      NodeTypeIds.webhookTrigger => NodeSaveAsDefaults.webhookPayload,
      _ => null,
    };
  }

  /// Returns a string that uniquely identifies the effective node sub-type.
  ///
  /// For `deviceControl` nodes this is the category value
  /// (`'camera'`, `'microphone'`, `'display'`, `'imu'`) so that each device
  /// category has its own independent duplicate counter.
  /// For all other types this is simply [nodeType].
  static String _effectiveNodeSubtype(
    String nodeType,
    Map<String, dynamic> config,
  ) {
    if (nodeType != NodeTypeIds.deviceControl) {
      return nodeType;
    }
    final category = config[NodeFieldKeys.category] as String?;
    return category ?? NodeTypeIds.deviceControl;
  }

  /// Runs [GraphAutoWireService] for this program (add/reorder/load).
  void _runGraphAutoWire() {
    if (!mounted) {
      return;
    }
    final container = _providerContainer;
    if (container == null) {
      return;
    }
    _suppressAutoFillListener = true;
    try {
      final live = container.read(simpleExecutionResultsProvider);
      container
          .read(graphAutoWireServiceProvider)
          .autoWireProgram(widget.program.id, liveResultsByNodeId: live);
    } finally {
      _suppressAutoFillListener = false;
    }
  }

  /// Resolves the registry idName for a deviceControl sub-type.
  String _resolveRegistryIdForAutoFill(SimpleNode node) {
    if (node.type != 'deviceControl') {
      return node.type;
    }
    return switch (node.config[GuidedEditorKeys.category] as String? ??
        GuidedEditorKeys.defaultCategory) {
      GuidedEditorKeys.categoryCamera => GuidedEditorKeys.categoryCamera,
      GuidedEditorKeys.categoryMicrophone =>
        GuidedEditorKeys.categoryMicrophone,
      GuidedEditorKeys.categoryImu => GuidedEditorKeys.categoryImu,
      _ => 'deviceControl',
    };
  }

  /// Returns true when both lists have identical elements in identical order.
  static bool _listsEqual(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  /// Resolves a palette idName to the canonical backend type + starter config.
  ///
  /// V2 rules:
  ///  - Required fields are always pre-set (e.g. category, loopType).
  ///  - Functional defaults the executor NEEDS are pre-set (cameraAction, etc.).
  ///  - Pure UX optional fields are left empty — user fills in the detail screen.
  ///  - Node-specific required fields (openclaw url/token, stt audioInputPath,
  ///    caption imageInputPath) are left empty — user fills via slot picker.
  ///    Speak Text accepts typed text or a Text Source.
  ({String actualType, Map<String, dynamic> config}) _resolveNodeAddition(
    String paletteType,
  ) {
    final config = <String, dynamic>{};
    var actualType = paletteType;

    switch (paletteType) {
      // ── Device / deviceControl sub-types ──────────────────────────────────
      // category is REQUIRED; action defaults are FUNCTIONAL (executor uses them)
      case NodeTypeIds.deviceControl:
        config[NodeFieldKeys.category] = DeviceCategory.display.value;
        config[NodeFieldKeys.displayAction] = DisplayAction.showText.value;
      case GuidedEditorKeys.categoryCamera:
        actualType = NodeTypeIds.deviceControl;
        config[NodeFieldKeys.category] = DeviceCategory.camera.value;
        config[NodeFieldKeys.cameraAction] = CameraAction.capture.value;
        config[NodeFieldKeys.quality] = DevicePhotoDefaults.qualityMedium;
      case GuidedEditorKeys.categoryMicrophone:
        actualType = NodeTypeIds.deviceControl;
        config[NodeFieldKeys.category] = DeviceCategory.microphone.value;
        config[NodeFieldKeys.audioAction] = AudioAction.record.value;
        config[NodeFieldKeys.recordDuration] =
            NodeConfigValues.defaultRecordDurationSeconds;
        // returnAudioBytes must be true so downstream STT/playMedia nodes
        // receive audio data — matches original _addNodeFromDrag behaviour.
        config[NodeFieldKeys.returnAudioBytes] = true;
      case GuidedEditorKeys.categoryImu:
        actualType = NodeTypeIds.deviceControl;
        config[NodeFieldKeys.category] = DeviceCategory.imu.value;
        config[NodeFieldKeys.imuAction] = NodeConfigValues.imuGetRaw;

      // ── HTTP API ──────────────────────────────────────────────────────────
      // V2: method + url are REQUIRED; responseType is a functional default
      case NodeTypeIds.httpApi:
        config[NodeFieldKeys.method] = HttpMethod.get.value;
        config[NodeFieldKeys.responseType] = ResponseType.json.value;
        config[NodeFieldKeys.saveAs] = NodeSaveAsDefaults.apiResponse;
        config[NodeFieldKeys.headers] = Map<String, String>.from(
          NodeConfigValues.httpDefaultHeaders,
        );
        // Photos / recordings go out only when the user turns these on.
        config[NodeFieldKeys.attachImage] = false;
        config[NodeFieldKeys.attachAudio] = false;

      // V2: n8n — POST by default, same responseType
      case NodeTypeIds.n8n:
        config[NodeFieldKeys.method] = HttpMethod.post.value;
        config[NodeFieldKeys.responseType] = ResponseType.json.value;
        config[NodeFieldKeys.saveAs] = NodeSaveAsDefaults.apiResponse;
        config[NodeFieldKeys.headers] = Map<String, String>.from(
          NodeConfigValues.httpDefaultHeaders,
        );
        config[NodeFieldKeys.attachImage] = false;
        config[NodeFieldKeys.attachAudio] = false;

      // ── AI ────────────────────────────────────────────────────────────────
      case NodeTypeIds.aiTranslate:
        config[NodeFieldKeys.targetLang] = NodeConfigValues.defaultLanguage;

      // ── Nodes with no auto-settable required fields ────────────────────────
      // openclaw: url + token are REQUIRED — user fills hook URL and bearer token
      case NodeTypeIds.openclaw:
        config[NodeFieldKeys.saveAs] = NodeSaveAsDefaults.openclawResult;
        config[NodeFieldKeys.name] = NodeConfigValues.openclawDefaultName;
        config[NodeFieldKeys.wakeMode] =
            NodeConfigValues.openclawDefaultWakeMode;

      // tts: textInputPath or typed text — user fills one
      // stt: audioInputPath REQUIRED → from upstream slot picker
      // caption: imageInputPath REQUIRED → from upstream slot picker

      // noaAi: pre-set saveAs so downstream {{noa_result}} references work
      case NodeTypeIds.noaAi:
        config[NodeFieldKeys.saveAs] = NodeConfigValues.noaResultKey;

      case NodeTypeIds.webhookTrigger:
        config[NodeFieldKeys.saveAs] = NodeSaveAsDefaults.webhookPayload;

      // waitFor, playMedia, saveFile, aiImageEdit → schema defaults apply
    }

    return (actualType: actualType, config: config);
  }

  Future<void> _onNodeTap(SimpleNode node) async {
    final didChange = await GuidedNodeDetailScreen.push(
      context,
      node: node,
      programId: widget.program.id,
    );
    if (didChange && mounted) {
      _markDirtySaving(node.id);
      _rebuildValidationCache();
    }
  }

  void _onNodeLongPress(
    BuildContext context,
    SimpleNode node, {
    required int index,
    required int totalCount,
  }) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NodeActionsSheet(
        node: node,
        canMoveUp: index > 0,
        canMoveDown: index < totalCount - 1,
        onMoveUp: () => _reorderNode(index, index - 1),
        onMoveDown: () => _reorderNode(index, index + 1),
        onDelete: () {
          ref
              .read(simpleGraphProvider(widget.program.id).notifier)
              .removeNode(node.id);
          _rebuildValidationCache();
          // Mark unsaved — auto-clears once the structural write completes.
          _markDirtySaving(
            node.id,
            duration: const Duration(milliseconds: 1500),
          );
        },
      ),
    );
  }

  void _reorderNode(int from, int to) {
    if (from == to || from < 0 || to < 0) {
      return;
    }
    HapticFeedback.selectionClick();
    ref
        .read(simpleGraphProvider(widget.program.id).notifier)
        .moveTopLevel(from, to);
    _markDirtySaving(
      GuidedEditorKeys.reorderSentinel,
      duration: const Duration(milliseconds: 1500),
    );
  }

  void _onErrorBadgeTap(SimpleNode node) {
    GuidedErrorHelper.show(context, node);
  }

  // ── Exit guard ────────────────────────────────────────────────────────────

  Future<bool> _onWillPop() async {
    if (_dirtyNodeIds.isEmpty) {
      return true;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(GuidedUiStrings.unsavedChangesTitle),
        content: const Text(GuidedUiStrings.unsavedChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(GuidedUiStrings.unsavedChangesStay),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              GuidedUiStrings.unsavedChangesLeave,
              style: AppTypography.body(context).copyWith(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final programId = widget.program.id;
    final graph = ref.watch(simpleGraphProvider(programId));
    final execState = ref.watch(
      simpleExecutionStateNotifierProvider.select(
        (s) => (
          isRunning: s.isRunning,
          programId: s.programId,
          currentlyRunningNodeId: s.currentlyRunningNodeId,
        ),
      ),
    );

    // One-time auto-fill for existing programs loaded from the DB.
    // Fills any slot fields that are empty because the program was built before
    // the auto-wiring system existed. Runs once after the first frame where the
    // graph is non-empty, outside the reactive listener to avoid looping.
    if (!_initialAutoFillDone && graph.topologicalOrder.isNotEmpty) {
      _initialAutoFillDone = true;
      _log.info(
        '[AutoFill] Initial load detected — '
        '${graph.topologicalOrder.length} nodes. Scheduling graph auto-wire.',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _log.info('[AutoFill] Running initial auto-fill now.');
          _runGraphAutoWire();
        }
      });
    }

    // Keep execution state provider alive
    ref.listen(simpleExecutionStateNotifierProvider, (prev, next) {
      _onExecutionStateChanged(prev, next, graph);
    });

    // Show output modal (image / audio / text) whenever any node produces a
    // result — mirrors the same listener registered in SwipeTabsPage.
    listenForPlayMediaResults(
      context: context,
      ref: ref,
      mounted: mounted,
      shellListener: false,
    );

    // Graph listener is registered once in initState() via listenManual.
    // Nothing to register here — avoids accumulating subscriptions on rebuild.

    // Gap 5 fix: guard by programId so we don't show another program's running state
    final isRunning =
        execState.isRunning && execState.programId == widget.program.id;
    final currentNodeId = execState.currentlyRunningNodeId;
    final accentColor = ProgramTheme.accentFallback(widget.program.color);

    // Watch in-flight AI suggestions (proposed/pending add_node ops with no nodeId yet
    // = the AI is currently building steps for this program)
    final allSuggestions = ref.watch(aiSuggestionsProvider(programId));
    final pendingSuggestionCount = allSuggestions
        .where(
          (s) =>
              ProgramConstants.activeSuggestionStatuses.contains(s.status) &&
              (s.op == 'add_node' || s.op == 'createNode') &&
              s.nodeId == null,
        )
        .length;

    final orderedNodes = graph.topologicalOrder
        .map((id) => graph.byId[id])
        .where((n) => n != null && !n.isSuggestion)
        .cast<SimpleNode>()
        .toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) {
          return;
        }
        final router = GoRouter.of(context);
        final canLeave = await _onWillPop();
        if (!mounted) {
          return;
        }
        if (canLeave) {
          _clearExecutionCacheOnExit();
          router.pop();
        }
      },
      child: Scaffold(
        backgroundColor: ProgramTheme.sheetBackground(context),
        appBar: _buildAppBar(context, accentColor, isRunning),
        body: Stack(
          children: [
            // ── Canvas (full width — panel overlays, does not squeeze rows) ─
            Positioned.fill(
              child: Column(
                children: [
                  if (orderedNodes.isNotEmpty) _buildViewSwitch(),
                  Expanded(
                    child:
                        _view == GuidedEditorView.flow &&
                            orderedNodes.isNotEmpty
                        ? GuidedFlowView(
                            nodes: orderedNodes,
                            stateOf: (node) =>
                                _resolveNodeState(node, currentNodeId),
                            onStepTap: _onNodeTap,
                          )
                        : _buildCanvas(
                            context,
                            orderedNodes,
                            currentNodeId,
                            isRunning,
                            accentColor,
                            pendingSuggestionCount,
                          ),
                  ),
                ],
              ),
            ),

            // ── Dim scrim + right Add Step slider ─────────────────────────
            if (_isNodePanelOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _isNodePanelOpen = false),
                  behavior: HitTestBehavior.opaque,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.28),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: GuidedNodePanel(
                  isOpen: _isNodePanelOpen,
                  onClose: () => setState(() => _isNodePanelOpen = false),
                  onNodeSelected: _onAddNode,
                ),
              ),
            ],
          ],
        ),

        // ── Bottom-right FABs: [+] and [▶] ───────────────────────────────
        floatingActionButton: _isNodePanelOpen
            ? null
            : Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Add step FAB (black)
                    if (!isRunning)
                      _FabButton(
                        onPressed: () =>
                            setState(() => _isNodePanelOpen = true),
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        icon: Icons.add_rounded,
                      ),

                    if (!isRunning) const SizedBox(width: 10),

                    // Run / Stop FAB (blue)
                    _FabButton(
                      onPressed: isRunning ? _onStopPressed : _onRunPressed,
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      icon: isRunning
                          ? Icons.stop_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    Color accentColor,
    bool isRunning,
  ) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        icon: Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 18,
          color: AppColors.textPrimary(context),
        ),
        onPressed: () async {
          final router = GoRouter.of(context);
          final canLeave = await _onWillPop();
          if (!mounted) {
            return;
          }
          if (canLeave) {
            _clearExecutionCacheOnExit();
            router.pop();
          }
        },
      ),
      title: Text(
        widget.program.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.title(context, fontSize: 15).copyWith(
          letterSpacing: 0.2,
          height: 1.0,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      centerTitle: true,
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(_dirtyNodeIds.isNotEmpty ? 20 : 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(height: 1, color: ProgramTheme.divider(context)),
            if (_dirtyNodeIds.isNotEmpty)
              Container(
                height: 19,
                color: ProgramTheme.insetSurface(context),
                alignment: Alignment.center,
                child: Text(
                  GuidedUiStrings.autoSaving,
                  style: ProgramTheme.editorAutoSave(context)
                      .copyWith(fontSize: 10, letterSpacing: 0.3),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewSwitch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: SlidingPillSegmentedControl<GuidedEditorView>(
            segments: const [
              PillSegment(
                value: GuidedEditorView.steps,
                label: GuidedUiStrings.viewSteps,
              ),
              PillSegment(
                value: GuidedEditorView.flow,
                label: GuidedUiStrings.viewFlow,
              ),
            ],
            selected: _view,
            onSelected: _setView,
          ),
        ),
      ),
    );
  }

  Widget _buildCanvas(
    BuildContext context,
    List<SimpleNode> orderedNodes,
    String? currentNodeId,
    bool isRunning,
    Color accentColor,
    int pendingSuggestionCount,
  ) {
    final isBuilding = pendingSuggestionCount > 0;

    // Empty canvas: if AI is building show skeletons, otherwise show CTA
    if (orderedNodes.isEmpty && !isBuilding) {
      return _EmptyCanvasState(
        onAddTapped: () => setState(() => _isNodePanelOpen = true),
        programColor: accentColor,
      );
    }

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        // ── Reorderable real nodes ────────────────────────────────────────
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverReorderableList(
            onReorderStart: (_) => HapticFeedback.mediumImpact(),
            // [to] is already the index after removing the dragged item.
            onReorderItem: _reorderNode,
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                builder: (context, child) {
                  final t = Curves.easeOutCubic.transform(animation.value);
                  return Material(
                    elevation: 2 + (8 * t),
                    color: Colors.transparent,
                    shadowColor: Colors.black.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(14),
                    child: Transform.scale(
                      scale: 1 + (0.015 * t),
                      child: child,
                    ),
                  );
                },
                child: child,
              );
            },
            itemCount: orderedNodes.length,
            itemBuilder: (context, index) {
              final node = orderedNodes[index];
              final nodeState = _resolveNodeState(node, currentNodeId);
              final isDirty = _dirtyNodeIds.contains(node.id);
              final isPreflight = _preflightHighlightNodeId == node.id;

              return _NodeRow(
                key: ValueKey(node.id),
                node: node,
                index: index,
                nodeState: nodeState,
                isDirty: isDirty,
                isPreflightHighlighted: isPreflight,
                isRunning: isRunning,
                isPanelOpen: _isNodePanelOpen,
                onTap: () => _onNodeTap(node),
                onLongPress: () => _onNodeLongPress(
                  context,
                  node,
                  index: index,
                  totalCount: orderedNodes.length,
                ),
                onErrorTap: () => _onErrorBadgeTap(node),
              );
            },
          ),
        ),

        // ── Skeleton rows (AI is building) ────────────────────────────────
        if (isBuilding)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _BuildingSkeletonRow(
                  index: orderedNodes.length + index,
                  accentColor: accentColor,
                ),
                childCount: pendingSuggestionCount,
              ),
            ),
          ),

        // "Noa is adding steps…" banner
        if (isBuilding)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    GuidedUiStrings.noaAddingSteps,
                    style: ProgramTheme.sheetSubtitle(context)
                        .copyWith(fontSize: 12, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),

        const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
      ],
    );
  }

  GuidedNodeState _resolveNodeState(SimpleNode node, String? currentNodeId) {
    return resolveNodeState(
      node: node,
      validationCache: _validationCache,
      currentlyRunningNodeId: currentNodeId,
      erroredNodeIds: _erroredNodeIds,
    );
  }

  void _onExecutionStateChanged(
    SimpleExecutionStateData? prev,
    SimpleExecutionStateData next,
    SimpleGraph graph,
  ) {
    if (!mounted) {
      return;
    }

    // Track errored node from failed execution
    if (next.hasError) {
      final errNode = next.currentlyRunningNodeId;
      if (errNode != null) {
        setState(() => _erroredNodeIds.add(errNode));
      }
    }

    // Flash success on completed execution
    if (next.isCompleted && prev?.isRunning == true) {
      for (final node in graph.nodes) {
        _flashSuccess(node.id);
      }
    }
  }

  void _flashSuccess(String nodeId) {
    _successFlashTimers[nodeId]?.cancel();
    setState(() => _successFlashNodeIds.add(nodeId));
    _successFlashTimers[nodeId] = Timer(const Duration(milliseconds: 600), () {
      if (mounted) {
        setState(() => _successFlashNodeIds.remove(nodeId));
      }
    });
  }
}

// ---------------------------------------------------------------------------
// Node row — wraps [GuidedNodeCard] with edge lines, step number, and reorder
// handle.
// ---------------------------------------------------------------------------

class _NodeRow extends StatefulWidget {
  final SimpleNode node;
  final int index;
  final GuidedNodeState nodeState;
  final bool isDirty;
  final bool isPreflightHighlighted;
  final bool isRunning;
  final bool isPanelOpen;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onErrorTap;

  const _NodeRow({
    super.key,
    required this.node,
    required this.index,
    required this.nodeState,
    required this.isDirty,
    required this.isPreflightHighlighted,
    required this.isRunning,
    required this.isPanelOpen,
    required this.onTap,
    required this.onLongPress,
    required this.onErrorTap,
  });

  @override
  State<_NodeRow> createState() => _NodeRowState();
}

class _NodeRowState extends State<_NodeRow> {
  /// When true, skip entrance effects so reorder rebuilds stay smooth.
  bool _skipEntrance = false;

  @override
  void initState() {
    super.initState();
    // After the first frame, never re-run entrance animations on this row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _skipEntrance = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.index;
    final isRunning = widget.isRunning;

    final Widget card = Expanded(
      child: GuidedNodeCard(
        node: widget.node,
        nodeState: widget.nodeState,
        isDirty: widget.isDirty,
        isPreflightHighlighted: widget.isPreflightHighlighted,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onErrorTap: widget.onErrorTap,
      ),
    );

    // Left chrome = step number + large drag handle (Material-style).
    // Wider hit target makes reordering much easier than a faint 20px icon.
    final Widget leading = isRunning
        ? SizedBox(
            width: 28,
            child: Text(
              '${index + 1}',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption(context),
            ),
          )
        : ReorderableDragStartListener(
            index: index,
            child: Semantics(
              label: 'Reorder step ${index + 1}',
              child: SizedBox(
                width: 52,
                height: 56,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${index + 1}',
                      style: AppTextStyles.caption(context)
                          .copyWith(fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                    Icon(
                      Icons.drag_indicator_rounded,
                      size: 22,
                      color: Colors.black.withValues(alpha: 0.45),
                    ),
                  ],
                ),
              ),
            ),
          );

    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [leading, const SizedBox(width: 4), card],
      ),
    );

    if (_skipEntrance) {
      return row;
    }

    return row
        .animate()
        .fadeIn(delay: (index * 40).ms, duration: 260.ms)
        .slideX(
          begin: 0.04,
          end: 0,
          delay: (index * 40).ms,
          curve: Curves.easeOutCubic,
        );
  }
}

// ---------------------------------------------------------------------------
// Squared FAB button — matches the mockup's [+] and [▶] style
// ---------------------------------------------------------------------------

class _FabButton extends StatelessWidget {
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;

  const _FabButton({
    required this.onPressed,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        child: SizedBox(
          width: 54,
          height: 54,
          child: Icon(icon, color: foregroundColor, size: 26),
        ),
      ),
    ).animate().scale(
      begin: const Offset(0.85, 0.85),
      duration: 300.ms,
      curve: Curves.easeOutBack,
    );
  }
}

// ---------------------------------------------------------------------------
// Empty state
// ---------------------------------------------------------------------------

class _EmptyCanvasState extends StatelessWidget {
  final VoidCallback onAddTapped;
  final Color programColor;

  const _EmptyCanvasState({
    required this.onAddTapped,
    required this.programColor,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: programColor.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.playlist_add_rounded,
                    size: 34,
                    color: programColor,
                  ),
                )
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .scaleXY(
                  begin: 1.0,
                  end: 1.04,
                  duration: 1800.ms,
                  curve: Curves.easeInOut,
                ),
            const SizedBox(height: 20),
            Text(
              GuidedUiStrings.emptyStateTitle,
              textAlign: TextAlign.center,
              style: AppTextStyles.sectionTitle(context),
            ),
            const SizedBox(height: 8),
            Text(
              GuidedUiStrings.emptyStateSubtitle,
              style: AppTextStyles.secondary(
                context,
                fontSize: 14,
              ).copyWith(height: 1.35),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            // Hug content width — do not stretch full screen.
            FilledButton(
              onPressed: () {
                HapticFeedback.lightImpact();
                onAddTapped();
              },
              style: FilledButton.styleFrom(
                backgroundColor: programColor,
                foregroundColor: Colors.white,
                elevation: 0,
                // Keep intrinsic width; theme may force infinity otherwise.
                minimumSize: const Size(0, 48),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(Icons.add_rounded, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    GuidedUiStrings.emptyStateButton,
                    style: AppTypography.body(context, fontSize: 15).copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Node actions sheet (reorder + delete)
// ---------------------------------------------------------------------------

class _NodeActionsSheet extends StatelessWidget {
  final SimpleNode node;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;

  const _NodeActionsSheet({
    required this.node,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final info = NodeDisplayRegistry.getNodeInfo(node.type);
    const radius = BorderRadius.vertical(top: Radius.circular(20));
    return Material(
      color: ProgramTheme.modalBackground(context),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          20 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: ProgramTheme.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              info?.displayName ?? node.label,
              style: AppTextStyles.title(context, fontSize: 16),
            ),
            const SizedBox(height: 16),
            if (canMoveUp)
              ListTile(
                leading: const Icon(Icons.arrow_upward_rounded),
                title: const Text(GuidedUiStrings.moveStepUpAction),
                onTap: () {
                  Navigator.of(context).pop();
                  onMoveUp();
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            if (canMoveDown)
              ListTile(
                leading: const Icon(Icons.arrow_downward_rounded),
                title: const Text(GuidedUiStrings.moveStepDownAction),
                onTap: () {
                  Navigator.of(context).pop();
                  onMoveDown();
                },
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: Colors.redAccent,
              ),
              title: Text(
                GuidedUiStrings.deleteStepAction,
                style: AppTypography.body(context).copyWith(
                  color: Colors.redAccent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () {
                Navigator.of(context).pop();
                onDelete();
              },
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(height: 4),
            ListTile(
              leading: const Icon(Icons.close_rounded),
              title: const Text(GuidedUiStrings.cancelAction),
              onTap: () => Navigator.of(context).pop(),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Building skeleton row — pulsing placeholder shown while the AI is
// mid-build (has proposed/pending add_node suggestions with no nodeId yet).
// Matches _NodeRow layout exactly so the transition to a real node is seamless.
// ---------------------------------------------------------------------------

class _BuildingSkeletonRow extends StatelessWidget {
  final int index;
  final Color accentColor;

  const _BuildingSkeletonRow({required this.index, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final baseColor = ProgramTheme.insetSurface(context);
    final shimmerColor = ProgramTheme.cardSurface(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child:
          Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Leading chrome placeholder (matches _NodeRow drag handle)
                  SizedBox(
                    width: 52,
                    child: Text(
                      '${index + 1}',
                      textAlign: TextAlign.center,
                      style: ProgramTheme.metaLabel(context)
                          .copyWith(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Card skeleton — matches GuidedNodeCard dimensions (80x88)
                  Container(
                        width: 80,
                        height: 88,
                        decoration: BoxDecoration(
                          color: baseColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.25),
                            width: 2,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: shimmerColor,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: 48,
                              height: 8,
                              decoration: BoxDecoration(
                                color: shimmerColor,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                      )
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .shimmer(
                        duration: 1400.ms,
                        color: accentColor.withValues(alpha: 0.15),
                        curve: Curves.easeInOut,
                      )
                      .scaleXY(
                        begin: 1.0,
                        end: 1.02,
                        duration: 1400.ms,
                        curve: Curves.easeInOut,
                      ),
                ],
              )
              .animate()
              .fadeIn(delay: (index * 80).ms, duration: 400.ms)
              .slideX(begin: 0.06, end: 0, delay: (index * 80).ms),
    );
  }
}
