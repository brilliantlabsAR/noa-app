import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/simple/utils/save_file_name.dart';
import 'package:noa/features/programs/simple/utils/share_bytes_to_phone.dart';
import 'package:just_audio/just_audio.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/simple/components/base_node.dart';
import 'package:noa/features/programs/simple/components/context_var_picker_button.dart';
import 'package:noa/features/programs/simple/components/context_variables_panel.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/simple_program_executor.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:path_provider/path_provider.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Mirrors [_matchesType] from context_var_picker_button.dart for the local picker.
/// Maps always pass — the user drills in to find the typed leaf value.
bool _matchesType(dynamic value, ContextVarDataType type) {
  if (type == ContextVarDataType.any) return true;
  // Maps: always show — can't detect nested types without deep inspection.
  if (value is Map) return true;
  if (type == ContextVarDataType.image) {
    return value is Uint8List || value is List;
  }
  if (type == ContextVarDataType.audio) {
    return value is Uint8List || value is List;
  }
  if (type == ContextVarDataType.text) {
    return value is String && value.isNotEmpty;
  }
  return true;
}

final _log = Logger('PlayMediaNode');

/// just_audio `.play()` activates AVAudioSession. iOS can refuse that while
/// LiveKit / a call / Siri holds the session (PlatformException 560557684).
Future<void> _safeAudioToggle(AudioPlayer player, {required bool pause}) async {
  try {
    if (pause) {
      await player.pause();
    } else {
      await player.play();
    }
  } catch (e) {
    _log.fine('Audio playback failed: $e');
  }
}

class PlayMediaNode extends ConsumerStatefulWidget {
  final String nodeId;
  final Map<String, dynamic> config;

  const PlayMediaNode({super.key, required this.nodeId, required this.config});

  @override
  ConsumerState<PlayMediaNode> createState() => _PlayMediaNodeState();

  static bool _dialogOpen = false;
  static String? _lastDialogSignature;

  /// Shows a centered, scrollable media result sheet on the root navigator.
  /// Dedupes rapid duplicate calls (e.g. shell + guided listeners).
  static Future<void> showMediaDialog({
    required BuildContext context,
    Uint8List? imageBytes,
    Uint8List? audioBytes,
    String? textContent,
    Map<String, dynamic> config = const {},
    String? dedupeKey,
  }) async {
    final signature =
        dedupeKey ??
        '${imageBytes?.lengthInBytes ?? 0}:'
            '${audioBytes?.lengthInBytes ?? 0}:'
            '${textContent?.hashCode ?? 0}';
    if (_dialogOpen && _lastDialogSignature == signature) {
      return;
    }
    if (_dialogOpen) {
      final rootCtx = app_router.RouterConfig.rootNavigatorKey.currentContext;
      if (rootCtx != null &&
          Navigator.of(rootCtx, rootNavigator: true).canPop()) {
        Navigator.of(rootCtx, rootNavigator: true).pop();
      }
    }

    final dialogContext =
        app_router.RouterConfig.rootNavigatorKey.currentContext ?? context;
    if (!dialogContext.mounted) {
      return;
    }

    _dialogOpen = true;
    _lastDialogSignature = signature;

    await showGeneralDialog<void>(
      context: dialogContext,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Dismiss media',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (ctx, animation, secondaryAnimation) {
        return Center(
          child: _MediaDialogBody(
            imageBytes: imageBytes,
            audioBytes: audioBytes,
            textContent: textContent,
            config: config,
          ),
        );
      },
      transitionBuilder: (ctx, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );

    _dialogOpen = false;
    _lastDialogSignature = null;
  }
}

class _MediaDialogBody extends StatefulWidget {
  final Uint8List? imageBytes;
  final Uint8List? audioBytes;
  final String? textContent;
  final Map<String, dynamic> config;

  const _MediaDialogBody({
    this.imageBytes,
    this.audioBytes,
    this.textContent,
    required this.config,
  });

  @override
  State<_MediaDialogBody> createState() => _MediaDialogBodyState();
}

class _MediaDialogBodyState extends State<_MediaDialogBody> {
  final _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  bool _initialized = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.audioBytes != null) {
      _initAudio();
    }
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _initAudio() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/dialog_audio.wav');
      await file.writeAsBytes(widget.audioBytes!);
      await _audioPlayer.setFilePath(file.path);
      _audioPlayer.playerStateStream.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying =
                state.playing &&
                state.processingState != ProcessingState.completed;
          });
          if (state.processingState == ProcessingState.completed) {
            _audioPlayer.seek(Duration.zero);
            _audioPlayer.pause();
          }
        }
      });
      if (!mounted) {
        return;
      }
      setState(() => _initialized = true);
    } catch (e) {
      _log.warning('Error init dialog audio: $e');
    }
  }

  void _togglePlay() {
    unawaited(_safeAudioToggle(_audioPlayer, pause: _isPlaying));
  }

  Future<void> _saveToPhone() async {
    if (_saving) {
      return;
    }
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    setState(() => _saving = true);
    try {
      final saved = await ShareBytesToPhone.shareMedia(
        imageBytes: widget.imageBytes,
        audioBytes: widget.audioBytes,
        text: widget.textContent,
        sharePositionOrigin: origin,
      );
      if (!saved && mounted) {
        showToast('Nothing to save yet', context, kind: AppToastKind.warning);
      }
    } catch (e) {
      if (mounted) {
        showToast('Could not save: $e', context, kind: AppToastKind.error);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showImage = widget.imageBytes != null;
    final showAudio =
        NodeResultMedia.hasPlayableAudioBytes(widget.audioBytes) &&
        _initialized;
    final showText =
        widget.textContent != null && widget.textContent!.trim().isNotEmpty;

    final size = MediaQuery.sizeOf(context);
    final maxWidth = (size.width * 0.92).clamp(280.0, 420.0);
    final maxHeight = size.height * 0.72;

    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Media result',
                          style: AppTextStyles.title(context, fontSize: 16),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Save to phone',
                        onPressed: _saving ? null : _saveToPhone,
                        icon: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save_alt_rounded),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: Scrollbar(
                    thumbVisibility: showText,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showImage) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: size.height * 0.42,
                                ),
                                child: Image.memory(
                                  widget.imageBytes!,
                                  // Decode no wider than the screen; Image.memory never upscales.
                                  cacheWidth:
                                      (MediaQuery.sizeOf(context).width *
                                              MediaQuery.devicePixelRatioOf(
                                                context,
                                              ))
                                          .round(),
                                  fit: BoxFit.contain,
                                  width: double.infinity,
                                ),
                              ),
                            ),
                            if (showAudio || showText)
                              const SizedBox(height: 14),
                          ],
                          if (showAudio) ...[
                            Container(
                              height: 48,
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      _isPlaying
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                    ),
                                    onPressed: _initialized
                                        ? _togglePlay
                                        : null,
                                  ),
                                  Text(
                                    'Playback',
                                    style: AppTextStyles.emphasis(
                                      context,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (showText) const SizedBox(height: 14),
                          ],
                          if (showText) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.55),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: SelectableText(
                                widget.textContent!,
                                style: AppTextStyles.primary(
                                  context,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayMediaNodeState extends ConsumerState<PlayMediaNode> {
  final _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  String? _audioPath;
  Uint8List? _lastAudioBytes;
  StreamSubscription<PlayerState>? _playerStateSub;

  @override
  void initState() {
    super.initState();
    // The ref.listen in build reports only later changes, so a node built
    // after its result arrived sets up its audio here.
    final result = ref.read(simpleExecutionResultProvider(widget.nodeId));
    final audioBytes = result == null ? null : _extractAudioBytes(result);
    if (audioBytes != null) {
      _initAudio(audioBytes);
    }
  }

  @override
  void dispose() {
    _playerStateSub?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _initAudio(Uint8List bytes) async {
    // Use listEquals for value-based deduplication (avoids re-init on every rebuild)
    if (_lastAudioBytes != null && listEquals(_lastAudioBytes, bytes)) return;
    _lastAudioBytes = bytes;

    try {
      final tempDir = await getTemporaryDirectory();
      // The node id comes from the server: keep it inside the temp folder.
      final file = File(
        '${tempDir.path}/${SaveFileName.sanitize(widget.nodeId)}_audio.wav',
      );
      await file.writeAsBytes(bytes);

      if (mounted) {
        setState(() {
          _audioPath = file.path;
        });
        await _audioPlayer.setFilePath(file.path);

        // Cancel any existing subscription before registering a new one
        await _playerStateSub?.cancel();
        _playerStateSub = _audioPlayer.playerStateStream.listen((state) {
          if (mounted) {
            setState(() {
              _isPlaying =
                  state.playing &&
                  state.processingState != ProcessingState.completed;
            });

            if (state.processingState == ProcessingState.completed) {
              _audioPlayer.seek(Duration.zero);
              _audioPlayer.pause();
            }
          }
        });
      }
    } catch (e) {
      _log.warning('Error initializing audio: $e');
    }
  }

  Uint8List? _extractAudioBytes(Map<dynamic, dynamic> result) {
    return NodeResultMedia.extractAudioBytes(result);
  }

  void _togglePlay() {
    if (_audioPath == null) {
      return;
    }
    unawaited(_safeAudioToggle(_audioPlayer, pause: _isPlaying));
  }

  @override
  Widget build(BuildContext context) {
    // Use ref.listen to react to result changes outside of build,
    // avoiding side-effects (file I/O, stream subscriptions) inside build().
    ref.listen(simpleExecutionResultProvider(widget.nodeId), (_, result) {
      if (result == null) return;
      final audioBytes = _extractAudioBytes(result);
      if (audioBytes != null) _initAudio(audioBytes);
    });

    final result = ref.watch(simpleExecutionResultProvider(widget.nodeId));
    if (result == null) {
      _log.fine('result is null for nodeId: ${widget.nodeId}');
      return Center(
        child: Text(
          'No Media',
          style: SimpleProgramTheme.mediaNodeCaption(context),
        ),
      );
    }

    _log.fine('Received result keys: ${result.keys}');
    final imageBytes = NodeResultMedia.extractImageBytes(result);
    _log.fine('image bytes: ${imageBytes?.lengthInBytes ?? 0}');

    final Uint8List? audioBytes = _extractAudioBytes(result);
    final hasPlayableAudio = NodeResultMedia.hasPlayableAudioBytes(audioBytes);

    // Audio init is handled by ref.listen above — not here in build()

    final textContent = NodeResultMedia.extractPlayMediaDisplayText(result);
    // Show each media type if its input slot is configured OR if data arrived
    // via legacy showXxx flags. Default to showing when data is present.
    final hasImageSlot =
        (widget.config['imageInputPath']?.toString() ?? '').isNotEmpty;
    final hasAudioSlot =
        (widget.config['audioInputPath']?.toString() ?? '').isNotEmpty;
    final hasTextSlot =
        (widget.config['textInputPath']?.toString() ?? '').isNotEmpty;
    final showImage = hasImageSlot || widget.config['showImage'] == true;
    final showAudio = hasAudioSlot || widget.config['showAudio'] == true;
    final showText = hasTextSlot || widget.config['showText'] == true;

    if ((imageBytes == null || !showImage) &&
        (!hasPlayableAudio || !showAudio) &&
        (textContent == null || !showText)) {
      return Center(
        child: Text(
          'Waiting for media...',
          style: SimpleProgramTheme.mediaNodeCaption(context),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (imageBytes != null && showImage)
          GestureDetector(
            onTap: () => PlayMediaNode.showMediaDialog(
              context: context,
              imageBytes: imageBytes,
            ),
            child: Container(
              height: 160,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                image: DecorationImage(
                  image: MemoryImage(imageBytes),
                  fit: BoxFit.cover,
                ),
              ),
              child: const Center(
                child: Icon(Icons.fullscreen, color: Colors.white70),
              ),
            ),
          ),

        if (imageBytes != null &&
            showImage &&
            (hasPlayableAudio && showAudio && _audioPath != null ||
                textContent != null && showText))
          const SizedBox(height: 8),

        if (hasPlayableAudio && showAudio && _audioPath != null)
          Container(
            height: 40,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                  onPressed: _togglePlay,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
                const SizedBox(width: 8),
                Text(
                  'Audio',
                  style: SimpleProgramTheme.mediaNodeSectionTitle(context),
                ),
              ],
            ),
          ),

        if (hasPlayableAudio &&
            showAudio &&
            _audioPath != null &&
            textContent != null &&
            showText)
          const SizedBox(height: 8),

        if (textContent != null && showText)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 1,
              ),
            ),
            child: Text(
              textContent,
              style: SimpleProgramTheme.nodeFieldSectionBody(context),
            ),
          ),
      ],
    );
  }
}

class PlayMediaSimpleNode extends BaseSimpleNode with DefaultNodeActions {
  const PlayMediaSimpleNode({
    super.key,
    required super.node,
    required super.programId,
    super.isSelected = false,
    super.onTap,
    super.onLongPress,
    super.inlineEditingConfig = const NodeInlineEditingConfig.comprehensive(),
    super.reorderIndex,
  });

  @override
  Widget? buildInlineEditableBody(BuildContext context, WidgetRef ref) {
    if (!inlineEditingConfig.enabled || node.isSuggestion) return null;
    return _PlayMediaEditor(
      node: node,
      programId: programId,
      leading: buildHeaderIcon(context, ref),
      trailing: buildHeaderActions(context, ref),
      reorderIndex: reorderIndex,
    );
  }

  @override
  Widget buildHeader(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Row(
      children: [
        if (buildHeaderIcon(context, ref) != null) ...[
          buildHeaderIcon(context, ref)!,
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            node.label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (buildHeaderActions(context, ref) != null)
          buildHeaderActions(context, ref)!,
      ],
    );
  }

  @override
  Widget? buildHeaderIcon(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.pink.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Icon(Icons.play_circle, color: Colors.pink, size: 16),
    );
  }

  @override
  Widget? buildHeaderActions(BuildContext context, WidgetRef ref) {
    return const NodeTypeBadge(nodeType: 'playMedia', color: Colors.pink);
  }

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlayMediaNode(nodeId: node.id, config: node.config),
        const SizedBox(height: 12),
        ContextVariablesPanel(programId: programId, node: node),
      ],
    );
  }

  @override
  NodeThemeData getThemeData(BuildContext context, NodeVisualState state) {
    final theme = Theme.of(context);
    if (state == NodeVisualState.normal) {
      return NodeThemeData(
        backgroundColor: SimpleProgramTheme.slateFieldBackground(context),
        borderColor: SimpleProgramTheme.slateFieldBorder(context),
        textColor: theme.colorScheme.onSurface,
        shadowColor: Colors.black.withValues(alpha: 0.1),
      );
    }
    return super.getThemeData(context, state);
  }
}

/// Always-expanded editor for PlayMediaSimpleNode with ⚡ picker.
class _PlayMediaEditor extends ConsumerStatefulWidget {
  final SimpleNode node;
  final String programId;
  final Widget? leading;
  final Widget? trailing;
  final int? reorderIndex;

  const _PlayMediaEditor({
    required this.node,
    required this.programId,
    this.leading,
    this.trailing,
    this.reorderIndex,
  });

  @override
  ConsumerState<_PlayMediaEditor> createState() => _PlayMediaEditorState();
}

class _PlayMediaEditorState extends ConsumerState<_PlayMediaEditor> {
  @override
  void dispose() {
    super.dispose();
  }

  void _save(String key, dynamic value) {
    final notifier = ref.read(simpleGraphProvider(widget.programId).notifier);
    notifier.updateNode(widget.node.id, {
      'config': {...widget.node.config, key: value},
    });
  }

  void _runNode() {
    ref
        .read(simpleProgramExecutorProvider)
        .runFromNode(widget.programId, widget.node.id);
  }

  /// Opens the context-var picker sheet filtered to [dataType] and passes the chosen template to [onInsert].
  void _openPicker(
    BuildContext context,
    void Function(String template) onInsert, {
    ContextVarDataType dataType = ContextVarDataType.any,
  }) {
    final graph = ref.read(simpleGraphProvider(widget.programId));
    final executionResults = ref.read(simpleExecutionResultsProvider);
    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(widget.node.id);

    // Build upstream map with unique keys (label-dedup fix)
    final Map<String, dynamic> upstream = {};
    if (myIndex > 0) {
      for (int i = myIndex - 1; i >= 0; i--) {
        final candidateId = order[i];
        final result = executionResults[candidateId];
        if (result == null) continue;
        final candidateNode = graph.byId[candidateId];
        final label = candidateNode?.label ?? candidateId;
        final shortId = candidateId.length > 6
            ? candidateId.substring(0, 6)
            : candidateId;
        final uniqueKey = upstream.containsKey(label)
            ? '$label ($shortId)'
            : label;
        upstream[uniqueKey] = result;

        // ── Shortcut entries for imageBytes / audioBytes ─────────────────
        // Surface these directly so the user doesn't have to drill in.
        // The label is the dot-notation key that the executor resolves.
        if (result is Map) {
          final imgVal = result['imageBytes'];
          final audVal = result['audioBytes'];
          if (imgVal != null &&
              (dataType == ContextVarDataType.any ||
                  dataType == ContextVarDataType.image)) {
            // Store a synthetic entry — value is the bytes, key is the
            // dot-notation segment so _buildTemplate emits {{Label.imageBytes}}
            final imgKey = '🖼 $uniqueKey → imageBytes';
            upstream[imgKey] = _BinaryShortcut(
              template: '{{$uniqueKey.imageBytes}}',
              preview: imgVal is List
                  ? '[${imgVal.length} bytes]'
                  : '${imgVal.runtimeType}',
            );
          }
          if (audVal != null &&
              (dataType == ContextVarDataType.any ||
                  dataType == ContextVarDataType.audio)) {
            final audKey = '🔊 $uniqueKey → audioBytes';
            upstream[audKey] = _BinaryShortcut(
              template: '{{$uniqueKey.audioBytes}}',
              preview: audVal is List
                  ? '[${audVal.length} bytes]'
                  : '${audVal.runtimeType}',
            );
          }
        }
      }
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NestedPickerSheet(
        upstream: upstream,
        dataType: dataType,
        onInsert: (tpl) {
          onInsert(tpl);
          Navigator.of(context).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = ProgramTheme.editorAccentLight;
    final hintColor = Colors.black.withValues(alpha: 0.4);

    final imageSlot = widget.node.config['imageInputPath'] as String? ?? '';
    final audioSlot = widget.node.config['audioInputPath'] as String? ?? '';
    final textSlot = widget.node.config['textInputPath'] as String? ?? '';

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ────────────────────────────────────────────────────────
          Row(
            children: [
              if (widget.reorderIndex != null)
                ReorderableDragStartListener(
                  index: widget.reorderIndex!,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 18,
                      color: hintColor,
                    ),
                  ),
                ),
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  widget.node.label,
                  style: SimpleProgramTheme.nodeEditorHeaderTitle(context),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
          const SizedBox(height: 12),

          // ── Media preview ─────────────────────────────────────────────────
          PlayMediaNode(nodeId: widget.node.id, config: widget.node.config),
          const SizedBox(height: 14),

          // ── Slot pickers ──────────────────────────────────────────────────
          _SlotPicker(
            icon: Icons.image_outlined,
            label: 'Image source',
            value: imageSlot,
            accentColor: accentColor,
            hintColor: hintColor,
            onTap: () => _openPicker(context, (tpl) {
              _save('imageInputPath', tpl);
            }, dataType: ContextVarDataType.image),
            onClear: imageSlot.isEmpty
                ? null
                : () => _save('imageInputPath', ''),
          ),
          const SizedBox(height: 8),
          _SlotPicker(
            icon: Icons.audio_file_outlined,
            label: 'Audio source',
            value: audioSlot,
            accentColor: accentColor,
            hintColor: hintColor,
            onTap: () => _openPicker(context, (tpl) {
              _save('audioInputPath', tpl);
            }, dataType: ContextVarDataType.audio),
            onClear: audioSlot.isEmpty
                ? null
                : () => _save('audioInputPath', ''),
          ),
          const SizedBox(height: 8),
          _SlotPicker(
            icon: Icons.text_snippet_outlined,
            label: 'Text / Narrative source',
            value: textSlot,
            accentColor: accentColor,
            hintColor: hintColor,
            onTap: () => _openPicker(context, (tpl) {
              _save('textInputPath', tpl);
            }, dataType: ContextVarDataType.text),
            onClear: textSlot.isEmpty ? null : () => _save('textInputPath', ''),
          ),

          const SizedBox(height: 12),

          // ── Run this node button ──────────────────────────────────────────
          OutlinedButton.icon(
            onPressed: _runNode,
            icon: Icon(Icons.play_arrow, size: 16, color: accentColor),
            label: Text(
              'Run this node',
              style: SimpleProgramTheme.nodeEditorRunLabel(
                context,
                color: accentColor,
              ),
            ),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: accentColor.withValues(alpha: 0.6)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Slot picker row ─────────────────────────────────────────────────────────

class _SlotPicker extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accentColor;
  final Color hintColor;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _SlotPicker({
    required this.icon,
    required this.label,
    required this.value,
    required this.accentColor,
    required this.hintColor,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final bg = Colors.black.withValues(alpha: 0.03);
    final borderColor = value.isNotEmpty
        ? accentColor.withValues(alpha: 0.6)
        : Colors.black.withValues(alpha: 0.14);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: value.isNotEmpty ? accentColor : hintColor,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: SimpleProgramTheme.nodeEditorFieldLabel(
                      context,
                      accent: hintColor,
                    ),
                  ),
                  if (value.isNotEmpty)
                    Text(
                      value,
                      style: SimpleProgramTheme.slotPickerValue(
                        context,
                        color: accentColor,
                        bold: true,
                      ),
                      overflow: TextOverflow.ellipsis,
                    )
                  else
                    Text(
                      'tap ⚡ to pick from upstream',
                      style: SimpleProgramTheme.slotPickerPlaceholder(
                        context,
                        color: hintColor,
                      ),
                    ),
                ],
              ),
            ),
            if (value.isNotEmpty && onClear != null)
              GestureDetector(
                onTap: onClear,
                child: Icon(Icons.close, size: 14, color: hintColor),
              )
            else
              Icon(
                Icons.bolt_rounded,
                size: 14,
                color: accentColor.withValues(alpha: 0.7),
              ),
          ],
        ),
      ),
    );
  }
}

// Re-export the nested picker sheet so _PlayMediaEditorState can use it directly.
// ignore: unused_element
class _NestedPickerSheet extends StatefulWidget {
  final Map<String, dynamic> upstream;
  final void Function(String template) onInsert;
  final ContextVarDataType dataType;

  const _NestedPickerSheet({
    required this.upstream,
    required this.onInsert,
    this.dataType = ContextVarDataType.any,
  });

  @override
  State<_NestedPickerSheet> createState() => _NestedPickerSheetState();
}

class _NestedPickerSheetState extends State<_NestedPickerSheet> {
  final List<_NcrumbX> _stack = [];

  @override
  void initState() {
    super.initState();
    _stack.add(
      _NcrumbX(label: 'Variables', segment: '', data: widget.upstream),
    );
  }

  _NcrumbX get _current => _stack.last;

  void _pushInto(String segment, dynamic data) {
    setState(
      () => _stack.add(_NcrumbX(label: segment, segment: segment, data: data)),
    );
  }

  void _pop() {
    if (_stack.length > 1) setState(() => _stack.removeLast());
  }

  String _buildTemplate(String leafKey) {
    final parts = _stack.skip(1).map((c) => c.segment).toList();
    parts.add(leafKey);
    return '{{${parts.join('.')}}}';
  }

  @override
  Widget build(BuildContext context) {
    final surface = SimpleProgramTheme.editorSurface(context);
    final borderColor = Colors.black.withValues(alpha: 0.08);
    final accentColor = ProgramTheme.editorAccentLight;
    final hintColor = Colors.black.withValues(alpha: 0.45);

    final entries = _buildEntries(_current.data);

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: hintColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 20, 10),
            child: Row(
              children: [
                if (_stack.length > 1)
                  IconButton(
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      size: 14,
                      color: accentColor,
                    ),
                    onPressed: _pop,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(left: 8, right: 4),
                    child: Icon(
                      Icons.bolt_rounded,
                      size: 14,
                      color: accentColor,
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (int i = 0; i < _stack.length; i++) ...[
                          if (i > 0)
                            Icon(
                              Icons.chevron_right,
                              size: 12,
                              color: hintColor,
                            ),
                          Text(
                            i == 0 ? 'VARIABLES' : _stack[i].segment,
                            style: SimpleProgramTheme.pickerCrumbLabel(
                              context,
                              color: i == _stack.length - 1
                                  ? accentColor
                                  : hintColor,
                              isActive: i == _stack.length - 1,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Text(
                  'tap to insert',
                  style: SimpleProgramTheme.overlayEmptyState(
                    context,
                    color: hintColor,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _stack.length == 1
                    ? 'No upstream variables yet.\nRun the program first.'
                    : 'Empty collection.',
                textAlign: TextAlign.center,
                style: SimpleProgramTheme.overlayEmptyState(
                  context,
                  color: hintColor,
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: entries.length,
                itemBuilder: (ctx, idx) {
                  final entry = entries[idx];
                  final canDrillIn = entry.value is Map || entry.value is List;
                  final isShortcut = entry.value is _BinaryShortcut;
                  final shortcut = isShortcut
                      ? entry.value as _BinaryShortcut
                      : null;
                  final template =
                      shortcut?.template ?? _buildTemplate(entry.key);
                  return InkWell(
                    onTap: canDrillIn
                        ? () => _pushInto(entry.key, entry.value)
                        : () => widget.onInsert(template),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: borderColor, width: 0.5),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: accentColor.withValues(alpha: 0.4),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              canDrillIn
                                  ? entry.key
                                  : (shortcut != null
                                        ? entry.key
                                        : '{{${entry.key}}}'),
                              style: SimpleProgramTheme.varTokenBadge(
                                context,
                                accentColor: accentColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _previewVal(entry.value),
                              style: SimpleProgramTheme.overlayVarValue(
                                context,
                                color: hintColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (canDrillIn) ...[
                            InkWell(
                              onTap: () => widget.onInsert(template),
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.add_circle_outline,
                                  size: 13,
                                  color: accentColor.withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: accentColor,
                            ),
                          ] else
                            Icon(
                              Icons.add_circle_outline,
                              size: 14,
                              color: accentColor,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  List<_EntryX> _buildEntries(dynamic data) {
    final list = <_EntryX>[];
    if (data is Map) {
      for (final kv in data.entries) {
        final v = kv.value;
        // Never skip binary shortcuts — they're pre-filtered.
        if (v is _BinaryShortcut) {
          list.add(_EntryX(key: kv.key.toString(), value: v));
          continue;
        }
        if (v is List && v.length > 500) continue;
        // At root level, apply type filtering
        if (_stack.length == 1 && widget.dataType != ContextVarDataType.any) {
          if (!_matchesType(v, widget.dataType)) continue;
        }
        list.add(_EntryX(key: kv.key.toString(), value: v));
      }
    } else if (data is List) {
      for (int i = 0; i < data.length && i < 200; i++) {
        list.add(_EntryX(key: i.toString(), value: data[i]));
      }
    }
    return list;
  }

  String _previewVal(dynamic v) {
    if (v == null) return 'null';
    if (v is _BinaryShortcut) return v.preview;
    if (v is String) return v.length > 50 ? '${v.substring(0, 50)}…' : v;
    if (v is Map) return '{${v.length} keys}';
    if (v is List) return '[${v.length} items]';
    final s = v.toString();
    return s.length > 50 ? '${s.substring(0, 50)}…' : s;
  }
}

class _NcrumbX {
  final String label, segment;
  final dynamic data;
  const _NcrumbX({
    required this.label,
    required this.segment,
    required this.data,
  });
}

class _EntryX {
  final String key;
  final dynamic value;
  const _EntryX({required this.key, required this.value});
}

/// Represents a direct binary shortcut (imageBytes / audioBytes)
/// that inserts a pre-built template string without drilling in.
class _BinaryShortcut {
  final String template;
  final String preview;
  const _BinaryShortcut({required this.template, required this.preview});
}
