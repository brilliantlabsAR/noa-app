import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/features/programs/guided/widgets/step_run_button.dart';
import 'package:noa/features/programs/utils/graph_auto_wire_live_result.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/guided/services/node_validation_service.dart';
import 'package:noa/features/programs/simple/components/node_field_builder.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/guided/widgets/guided_node_output_panel.dart';
import 'package:noa/features/programs/guided/widgets/live_captions_setup_section.dart';
import 'package:noa/features/programs/guided/widgets/teleprompter_setup_section.dart';
import 'package:noa/features/programs/guided/widgets/webhook_trigger_setup_section.dart';
import 'package:noa/features/programs/services/program_run_preparer.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/widgets/candy/candy.dart';

final _log = Logger('GuidedNodeDetailScreen');

class GuidedNodeDetailScreen extends ConsumerStatefulWidget {
  final SimpleNode node;
  final String programId;

  const GuidedNodeDetailScreen({
    super.key,
    required this.node,
    required this.programId,
  });

  static Future<bool> push(
    BuildContext context, {
    required SimpleNode node,
    required String programId,
  }) async {
    final result = await Navigator.of(context).push<bool>(
      _ScaleFadeRoute(
        builder: (_) =>
            GuidedNodeDetailScreen(node: node, programId: programId),
      ),
    );
    return result ?? false;
  }

  @override
  ConsumerState<GuidedNodeDetailScreen> createState() =>
      _GuidedNodeDetailScreenState();
}

class _GuidedNodeDetailScreenState extends ConsumerState<GuidedNodeDetailScreen>
    with WidgetsBindingObserver {
  /// Live working copy — pre-filled from existing node config.
  late Map<String, dynamic> _workingConfig;

  /// Only set (and shown) after the user taps Apply and fails validation.
  String? _applyError;

  bool _hasChanges = false;

  Timer? _debounce;

  /// True while a single-node test run is in progress.
  bool _isRunningNode = false;

  /// Expand output panel after a test run from this screen.
  bool _expandOutputAfterRun = false;

  /// Controller for the node label (name) text field.
  late TextEditingController _labelController;

  /// Scrolls the form so the focused field stays visible above the keyboard.
  final ScrollController _formScrollController = ScrollController();

  /// Debounce ensureVisible until the keyboard finishes opening.
  Timer? _keyboardScrollTimer;

  /// Teleprompter: the typed Text, for its live Halo preview without
  /// rebuilding the form on every key.
  late final ValueNotifier<String> _teleprompterText;

  @override
  void initState() {
    super.initState();
    final rawConfig = Map<String, dynamic>.from(widget.node.config);
    _workingConfig = ProgramConstants.populateDefaults(
      widget.node.type,
      rawConfig,
    );
    _labelController = TextEditingController(text: widget.node.label);
    _teleprompterText = ValueNotifier(
      _workingConfig[NodeFieldKeys.text]?.toString() ?? '',
    );
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_onFocusChanged);

    if (_configMissingDefaults(rawConfig, _workingConfig)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _hasChanges = true;
          _autoSave();
        }
      });
    }
  }

  bool _configMissingDefaults(
    Map<String, dynamic> raw,
    Map<String, dynamic> populated,
  ) {
    for (final key in populated.keys) {
      if (!raw.containsKey(key)) {
        return true;
      }
      final rawVal = raw[key];
      final popVal = populated[key];
      // Empty optional fields filled by populateDefaults (e.g. recordDuration).
      if ((rawVal == null || rawVal.toString().trim().isEmpty) &&
          popVal != null &&
          popVal.toString().trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _keyboardScrollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_onFocusChanged);
    _formScrollController.dispose();
    _labelController.dispose();
    _teleprompterText.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    // Keyboard open/close — re-scroll after inset settles.
    if (FocusManager.instance.primaryFocus?.hasFocus == true) {
      _scheduleScrollFocusedFieldIntoView();
    }
  }

  void _onFocusChanged() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus.context == null) {
      return;
    }
    // Only react to editable fields on this route.
    if (focus.context!
            .findAncestorStateOfType<_GuidedNodeDetailScreenState>() !=
        this) {
      return;
    }
    _scheduleScrollFocusedFieldIntoView();
  }

  void _scheduleScrollFocusedFieldIntoView() {
    _keyboardScrollTimer?.cancel();
    // Wait for keyboard inset animation before measuring visibility.
    _keyboardScrollTimer = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) {
        return;
      }
      final focus = FocusManager.instance.primaryFocus;
      final ctx = focus?.context;
      if (ctx == null || !ctx.mounted || focus?.hasFocus != true) {
        return;
      }
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        // Keep the field in the upper portion of the remaining viewport.
        alignment: 0.12,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      );
    });
  }

  void _onFieldChanged(String field, dynamic value) {
    _workingConfig[field] = value;
    _hasChanges = true;
    if (field == NodeFieldKeys.text) {
      _teleprompterText.value = value?.toString() ?? '';
    }

    const autoSlotsKey = GuidedEditorKeys.autoSlotsKey;
    final autoSlots = List<String>.from(
      (_workingConfig[autoSlotsKey] as List?)?.cast<String>() ?? [],
    );
    if (autoSlots.remove(field)) {
      _workingConfig[autoSlotsKey] = autoSlots;
    }

    // Emptying a field is a choice: auto-wire must not fill it again. Setting
    // it again hands it back.
    const userClearedKey = GuidedEditorKeys.userClearedKey;
    final userCleared = List<String>.from(
      (_workingConfig[userClearedKey] as List?)?.cast<String>() ?? [],
    );
    final cleared = value == null || value.toString().trim().isEmpty;
    var changed = false;
    if (cleared) {
      if (!userCleared.contains(field)) {
        userCleared.add(field);
        changed = true;
      }
    } else {
      changed = userCleared.remove(field);
    }
    if (changed) {
      _workingConfig[userClearedKey] = userCleared;
      _log.info(
        '[AUTOWIRE] user ${cleared ? 'cleared' : 'set'} '
        '${widget.node.label}.$field → userCleared=$userCleared',
      );
    }

    // An API / webhook reply from before this edit no longer matches: drop
    // it so the "run it first" prompt returns and no stale fields are offered.
    if (GraphAutoWireLiveResult.complexJsonNodeTypes.contains(
      widget.node.type,
    )) {
      ref
          .read(simpleExecutionResultsProvider.notifier)
          .clearForNode(widget.node.id);
    }

    if (_applyError != null) {
      setState(() => _applyError = null);
    }

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _autoSave);
  }

  void _autoSave() {
    if (!mounted) {
      return;
    }
    try {
      final config = Map<String, dynamic>.from(_workingConfig);
      if (widget.node.type == NodeTypeIds.httpApi ||
          widget.node.type == NodeTypeIds.n8n) {
        // The headers editor saves these itself; this screen's copy is from
        // when it opened and would put back headers added since.
        config
          ..remove(NodeFieldKeys.headers)
          ..remove('privateHeaders')
          ..remove(MiniAppNodeSecrets.privateHeadersKey);
      }
      ref.read(simpleGraphProvider(widget.programId).notifier).updateNode(
        widget.node.id,
        {'config': config},
      );
      _log.info('Auto-saved node ${widget.node.id}');
    } catch (e) {
      _log.warning('Auto-save failed for node ${widget.node.id}: $e');
    }
  }

  /// Runs from this node onwards as a quick test, saving current config first.
  Future<void> _onRunNode() async {
    // Save any pending changes first
    if (_debounce?.isActive == true) {
      _debounce!.cancel();
      _autoSave();
    }

    setState(() => _isRunningNode = true);
    HapticFeedback.lightImpact();

    try {
      final preparer = ref.read(programRunPreparerProvider);
      final result = await preparer.runThroughNode(
        widget.programId,
        widget.node.id,
      );
      if (!mounted) {
        return;
      }
      if (!result.ok) {
        return;
      }
      setState(() => _expandOutputAfterRun = true);
      LocalNotification.showSuccess(
        GuidedUiStrings.ranSuccessfully,
        duration: const Duration(seconds: 2),
      );
    } catch (e) {
      _log.warning('Single node run failed: $e');
      if (!mounted) {
        return;
      }
      LocalNotification.showError(
        '${GuidedUiStrings.runFailedPrefix}$e',
        duration: const Duration(seconds: 3),
      );
    } finally {
      if (mounted) {
        setState(() => _isRunningNode = false);
      }
    }
  }

  void _onStopRun() {
    ref.read(simpleExecutionStateNotifierProvider.notifier).stopExecution();
  }

  void _onCancel() {
    _debounce?.cancel();
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  void _onApply() {
    if (_debounce?.isActive == true) {
      _debounce!.cancel();
      _autoSave();
    }

    final tempNode = widget.node.copyWith(config: _workingConfig);
    final result = NodeValidationService.validate(tempNode);

    if (!result.isValid) {
      setState(() {
        _applyError = NodeValidationService.humanReadableError(
          result.errors.first,
        );
      });
      HapticFeedback.mediumImpact();
      return;
    }

    HapticFeedback.lightImpact();
    if (mounted) {
      Navigator.of(context).pop(_hasChanges);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = NodeDisplayRegistry.getNodeInfoForStep(
      widget.node.type,
      widget.node.config,
    );
    final name = info?.displayName ?? widget.node.label;

    // Temp node with current working config — NodeFieldBuilder reads from this.
    final tempNode = widget.node.copyWith(config: _workingConfig);

    final dividerColor = ProgramTheme.divider(context);
    // A run of this app started anywhere (editor Run, voice, this screen).
    final appRunning = ref.watch(
      simpleExecutionStateNotifierProvider.select(
        (s) => s.isRunning && s.programId == widget.programId,
      ),
    );

    return Scaffold(
      backgroundColor: ProgramTheme.sheetBackground(context),
      // Scaffold body shrinks when keyboard appears — bottom bar lifts,
      // scroll area contracts. No manual viewInsets arithmetic needed.
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Title ──────────────────────────────────────────────────────
            // Title centred between two equal 40 px slots; the right one holds
            // the run control, so its ring has room and never clips.
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  const SizedBox(width: StepRunButton.size),
                  Expanded(
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.title(context, fontSize: 15),
                    ),
                  ),
                  StepRunButton(
                    isRunning: _isRunningNode || appRunning,
                    onRun: _onRunNode,
                    onStop: _onStopRun,
                  ),
                ],
              ),
            ),

            Container(height: 1, color: dividerColor),

            // ── Scrollable fields ──────────────────────────────────────────
            // Do not wrap fields in an opaque tap-to-unfocus GestureDetector —
            // that steals the first tap from TextFields (double-tap to focus).
            Expanded(
              child: SingleChildScrollView(
                controller: _formScrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                // Scaffold already shrinks for the keyboard
                // (resizeToAvoidBottomInset). Keep modest bottom padding so
                // the last field can scroll above the Apply bar.
                padding: const EdgeInsets.fromLTRB(0, 0, 0, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Error banner — only shown after a failed Apply tap.
                    if (_applyError != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: _ErrorBanner(message: _applyError!),
                      ),
                    ],

                    _StepNameSection(
                      node: widget.node,
                      programId: widget.programId,
                      labelController: _labelController,
                      onLabelChanged: () {
                        _hasChanges = true;
                      },
                    ),

                    if (widget.node.type == NodeTypeIds.webhookTrigger)
                      WebhookTriggerSetupSection(
                        programId: widget.programId,
                        nodeId: widget.node.id,
                        nodeLabel: _labelController.text,
                        initialWebhookUrl:
                            _workingConfig[NodeFieldKeys.webhookUrl]
                                ?.toString() ??
                            '',
                        initialWebhookId:
                            _workingConfig[NodeFieldKeys.webhookId]
                                ?.toString() ??
                            '',
                        onFieldChanged: _onFieldChanged,
                      ),

                    if (widget.node.type == NodeTypeIds.teleprompter)
                      TeleprompterSetupSection(
                        initialConfig: _workingConfig,
                        typedText: _teleprompterText,
                        onFieldChanged: _onFieldChanged,
                      ),

                    if (widget.node.type == NodeTypeIds.liveCaptions ||
                        widget.node.type == NodeTypeIds.liveTranslator)
                      LiveCaptionsSetupSection(
                        translator:
                            widget.node.type == NodeTypeIds.liveTranslator,
                        initialConfig: _workingConfig,
                        onFieldChanged: _onFieldChanged,
                      ),

                    // Live Captions / Translator settings all live in their
                    // own section above.
                    if (widget.node.type != NodeTypeIds.liveCaptions &&
                        widget.node.type != NodeTypeIds.liveTranslator)
                      NodeFieldBuilder(
                        node: tempNode,
                        onFieldChanged: _onFieldChanged,
                        autoSave: true,
                        programId: widget.programId,
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        showValidationLabels: false,
                        showOptionalValidators: false,
                        showInlineSuffixValidators: false,
                        showDefaultHints: false,
                        compactTypography: true,
                      ),

                    // Extra space so the last field can scroll clear of the
                    // sticky Apply bar after ensureVisible.
                    const SizedBox(height: 120),
                  ],
                ),
              ),
            ),

            // Free vertical space for the focused field while typing.
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              GuidedNodeOutputPanel(
                nodeId: widget.node.id,
                expandAfterRun: _expandOutputAfterRun,
                dividerColor: dividerColor,
              ),

            Container(height: 1, color: dividerColor),

            // ── Cancel / Apply bar ────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Row(
                children: [
                  TextButton(
                    onPressed: _onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.textSecondary(context),
                    ),
                    child: Text(
                      GuidedUiStrings.cancelAction,
                      style: AppTypography.body(context, fontSize: 13),
                    ),
                  ),

                  const Spacer(),

                  FilledButton(
                    onPressed: _onApply,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      GuidedUiStrings.applyLabel,
                      style: AppTypography.body(context, fontSize: 13).copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ).animate().scale(
                    begin: const Offset(0.96, 0.96),
                    duration: 200.ms,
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
// _ScaleFadeRoute — scale from center, no slide
// ---------------------------------------------------------------------------

class _ScaleFadeRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;

  _ScaleFadeRoute({required this.builder}) : super(fullscreenDialog: false);

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.93, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// _ErrorBanner
// ---------------------------------------------------------------------------

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.redAccent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.body(
                context,
                fontSize: 12,
              ).copyWith(color: Colors.redAccent, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 250.ms).slideY(begin: -0.08, end: 0);
  }
}

// ---------------------------------------------------------------------------
// Step name + compact "about this step" toggle
// ---------------------------------------------------------------------------

class _StepNameSection extends ConsumerStatefulWidget {
  const _StepNameSection({
    required this.node,
    required this.programId,
    required this.labelController,
    required this.onLabelChanged,
  });

  final SimpleNode node;
  final String programId;
  final TextEditingController labelController;
  final VoidCallback onLabelChanged;

  @override
  ConsumerState<_StepNameSection> createState() => _StepNameSectionState();
}

class _StepNameSectionState extends ConsumerState<_StepNameSection> {
  bool _infoExpanded = false;

  @override
  Widget build(BuildContext context) {
    final info = NodeDisplayRegistry.getNodeInfoForStep(
      widget.node.type,
      widget.node.config,
    );
    final hasInfo = _stepInfoHasContent(widget.node, info);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  GuidedUiStrings.stepNameLabel,
                  style: AppTextStyles.emphasis(context, fontSize: 12),
                ),
              ),
              if (hasInfo)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  tooltip: GuidedUiStrings.aboutThisStep,
                  onPressed: () {
                    setState(() => _infoExpanded = !_infoExpanded);
                  },
                  icon: Icon(
                    _infoExpanded
                        ? Icons.expand_less_rounded
                        : Icons.info_outline_rounded,
                    size: 18,
                    color: info?.accentColor ?? AppColors.primary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: widget.labelController,
            textCapitalization: TextCapitalization.words,
            style: AppTextStyles.input(
              context,
              fontSize: 13,
            ).copyWith(fontWeight: FontWeight.w400),
            decoration: CandyStyle.decorate(
              InputDecoration(
                hintText: GuidedUiStrings.stepNameHint,
                hintStyle: AppTextStyles.hint(context, fontSize: 12),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                prefixIcon: const Icon(Icons.label_outline_rounded, size: 18),
              ),
            ),
            onChanged: (val) {
              widget.onLabelChanged();
              ref
                  .read(simpleGraphProvider(widget.programId).notifier)
                  .updateNode(widget.node.id, {'label': val});
            },
            onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          ),
          if (_infoExpanded && hasInfo) ...[
            const SizedBox(height: 8),
            _StepInfoPanel(node: widget.node, info: info!),
          ],
        ],
      ),
    );
  }
}

bool _stepInfoHasContent(SimpleNode node, NodeDisplayInfo? info) {
  if (info == null) {
    return false;
  }
  final schema = ProgramConstants.getNodeSchema(node.type);
  final requiredFields = schema['requiredFields'] as List<String>? ?? [];
  final missingFields = requiredFields.where((f) {
    final v = node.config[f];
    return v == null || v.toString().trim().isEmpty;
  }).toList();

  return info.description.isNotEmpty ||
      info.hardwareReq != NodeHardwareReq.none ||
      info.outputKeys.isNotEmpty ||
      info.bestPlacedAfter.isNotEmpty ||
      missingFields.isNotEmpty;
}

class _StepInfoPanel extends StatelessWidget {
  const _StepInfoPanel({required this.node, required this.info});

  final SimpleNode node;
  final NodeDisplayInfo info;

  @override
  Widget build(BuildContext context) {
    final schema = ProgramConstants.getNodeSchema(node.type);
    final requiredFields = schema['requiredFields'] as List<String>? ?? [];
    final missingFields = requiredFields.where((f) {
      final v = node.config[f];
      return v == null || v.toString().trim().isEmpty;
    }).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: ProgramTheme.insetSurface(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ProgramTheme.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (info.description.isNotEmpty) ...[
            Text(
              info.description,
              style: AppTextStyles.secondary(context).copyWith(height: 1.4),
            ),
            const SizedBox(height: 8),
          ],
          if (info.hardwareReq != NodeHardwareReq.none) ...[
            _InfoChip(
              icon: info.hardwareReq.icon,
              color: info.hardwareReq.color,
              label: info.hardwareReq.label,
            ),
            const SizedBox(height: 6),
          ],
          if (missingFields.isNotEmpty) ...[
            _InfoChip(
              icon: Icons.warning_amber_rounded,
              color: Colors.redAccent,
              label:
                  '${GuidedUiStrings.stillNeedsPrefix}${missingFields.join(', ')}',
            ),
            const SizedBox(height: 6),
          ],
          if (info.outputKeys.isNotEmpty) ...[
            _InfoChip(
              icon: Icons.output_rounded,
              color: AppColors.primary,
              label:
                  '${GuidedUiStrings.producesPrefix}${info.outputKeys.map((k) => '{{$k}}').join(', ')}',
            ),
            const SizedBox(height: 6),
          ],
          if (info.bestPlacedAfter.isNotEmpty)
            _InfoChip(
              icon: Icons.tips_and_updates_rounded,
              color: ProgramTheme.success,
              label: info.bestPlacedAfter,
            ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _InfoChip({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: AppTypography.body(context, fontSize: 11).copyWith(
              fontFamily: 'Courier',
              fontWeight: FontWeight.w500,
              color: color.withValues(alpha: 0.9),
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}
