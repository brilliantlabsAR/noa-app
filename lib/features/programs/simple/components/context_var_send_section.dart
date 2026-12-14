import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// A collapsible section that lists ALL upstream context variables (including
/// binary blobs like imageBytes / audioBytes) and lets the user toggle which
/// ones will be injected into the request.
///
/// Toggle state is persisted in `node.config['contextVarsSend']` as
/// `Map<String, bool>` (key → include).
class ContextVarSendSection extends ConsumerStatefulWidget {
  final String programId;
  final SimpleNode node;
  final Color? accentColor;
  final bool initiallyExpanded;

  /// Optional extra hint text shown at the bottom of the expanded section.
  final String? footnote;

  const ContextVarSendSection({
    super.key,
    required this.programId,
    required this.node,
    this.accentColor,
    this.initiallyExpanded = false,
    this.footnote,
  });

  @override
  ConsumerState<ContextVarSendSection> createState() =>
      _ContextVarSendSectionState();
}

class _ContextVarSendSectionState extends ConsumerState<ContextVarSendSection> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  Map<String, bool> _sendMap(List<_VarEntry> entries) {
    final raw = widget.node.config['contextVarsSend'];
    final stored = (raw is Map)
        ? Map<String, bool>.fromEntries(
            raw.entries.map((e) => MapEntry(e.key.toString(), e.value == true)),
          )
        : <String, bool>{};
    final result = <String, bool>{};
    for (final e in entries) {
      result[e.key] = stored.containsKey(e.key) ? stored[e.key]! : true;
    }
    return result;
  }

  void _toggle(String key, bool value, Map<String, bool> current) {
    final updated = Map<String, bool>.from(current)..[key] = value;
    ref.read(simpleGraphProvider(widget.programId).notifier).updateNode(
      widget.node.id,
      {
        'config': {...widget.node.config, 'contextVarsSend': updated},
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final graph = ref.watch(simpleGraphProvider(widget.programId));
    final accent =
        widget.accentColor ?? SimpleProgramTheme.editorAccent(context);
    final border = Colors.black.withValues(alpha: 0.1);
    final surface = Colors.white.withValues(alpha: 0.7);
    final hint = Colors.black.withValues(alpha: 0.4);
    final text = ProgramTheme.textPrimary(context);

    // Collect ALL upstream variables including binary from the most-recent node
    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(widget.node.id);
    final entries = <_VarEntry>[];

    // Rebuild only when the nearest upstream node with a result changes, not
    // on every node result of the run (the results map keeps each node's map).
    final nearest = ref.watch(
      simpleExecutionResultsProvider.select((results) {
        for (int i = myIndex - 1; i >= 0; i--) {
          final r = results[order[i]];
          if (r is Map && r.isNotEmpty) {
            return (id: order[i], result: r);
          }
        }
        return null;
      }),
    );

    if (nearest != null) {
      final id = nearest.id;
      final nodeLabel = graph.byId[id]?.label ?? id;
      nearest.result.forEach((k, v) {
        entries.add(_VarEntry.from(k.toString(), v, nodeLabel));
      });
    }

    final sendMap = _sendMap(entries);
    final enabledCount = sendMap.values.where((v) => v).length;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header ──────────────────────────────────────────────────────────
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Icon(Icons.input_rounded, size: 14, color: accent),
                  const SizedBox(width: 8),
                  Text(
                    'CONTEXT',
                    style: SimpleProgramTheme.contextPanelHeader(
                      context,
                      color: accent,
                    ),
                  ),
                  const Spacer(),
                  if (entries.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.4),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        '$enabledCount/${entries.length} sending',
                        style: SimpleProgramTheme.contextSendBadge(
                          context,
                          color: accent,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                    color: hint,
                  ),
                ],
              ),
            ),
          ),

          // ── Body ────────────────────────────────────────────────────────────
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: border),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      'No upstream results yet. Run the program first.',
                      style: SimpleProgramTheme.contextPanelEmpty(
                        context,
                        color: hint,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  ...entries.map(
                    (e) => _buildRow(
                      e,
                      sendMap[e.key] ?? true,
                      sendMap,
                      accent,
                      border,
                      text,
                      hint,
                    ),
                  ),
                if (entries.isNotEmpty) ...[
                  if (widget.footnote != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                      child: Text(
                        widget.footnote!,
                        style: SimpleProgramTheme.contextSendFootnote(
                          context,
                          color: hint,
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Text(
                      'Enabled variables are injected into the request.',
                      style: SimpleProgramTheme.contextSendFootnote(
                        context,
                        color: hint,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    _VarEntry e,
    bool enabled,
    Map<String, bool> sendMap,
    Color accent,
    Color border,
    Color text,
    Color hint,
  ) {
    final badgeColor = e.isBinary ? ProgramTheme.warning : accent;
    // Switch.adaptive tints the thumb on Material and the track on Cupertino.
    final platform = Theme.of(context).platform;
    final isCupertinoSwitch =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: border, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // Type / emoji badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: badgeColor.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Text(
              e.isBinary ? e.typeBadge : e.typeBadge,
              style: SimpleProgramTheme.varTokenBadge(
                context,
                accentColor: badgeColor.withValues(alpha: 0.9),
              ),
            ),
          ),
          const SizedBox(width: 6),
          // Leading emoji for known binary types
          if (e.emoji != null) ...[
            Text(e.emoji!, style: SimpleProgramTheme.sectionBody(context)),
            const SizedBox(width: 4),
          ],
          // Key + preview
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.key,
                  style:
                      SimpleProgramTheme.overlayVarKey(
                        context,
                        color: enabled ? text : hint,
                      ).copyWith(
                        decoration: enabled ? null : TextDecoration.lineThrough,
                      ),
                ),
                if (e.preview.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    e.preview,
                    style: SimpleProgramTheme.overlayVarValue(
                      context,
                      color: hint,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Toggle
          Transform.scale(
            scale: 0.75,
            child: Switch.adaptive(
              value: enabled,
              onChanged: (v) => _toggle(e.key, v, sendMap),
              activeThumbColor: isCupertinoSwitch ? null : badgeColor,
              activeTrackColor: isCupertinoSwitch ? badgeColor : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Entry model ──────────────────────────────────────────────────────────────

class _VarEntry {
  final String key;
  final String nodeLabel;
  final String preview;
  final String typeBadge;
  final bool isBinary;
  final String? emoji;

  const _VarEntry({
    required this.key,
    required this.nodeLabel,
    required this.preview,
    required this.typeBadge,
    this.isBinary = false,
    this.emoji,
  });

  factory _VarEntry.from(String key, dynamic v, String nodeLabel) {
    // ── Binary blobs (Uint8List / List<int> lookalikes) ──────────────────────
    if (v is Uint8List) {
      final kb = (v.lengthInBytes / 1024).toStringAsFixed(1);
      final emoji = _binaryEmoji(key);
      return _VarEntry(
        key: key,
        nodeLabel: nodeLabel,
        preview: '$kb KB · ${v.lengthInBytes} bytes',
        typeBadge: 'bin',
        isBinary: true,
        emoji: emoji,
      );
    }
    // Large typed List that smells like binary data
    if (v is List && v.length > 500) {
      final emoji = _binaryEmoji(key);
      return _VarEntry(
        key: key,
        nodeLabel: nodeLabel,
        preview: '${v.length} bytes (binary)',
        typeBadge: 'bin',
        isBinary: true,
        emoji: emoji,
      );
    }
    // ── Scalars / Maps / Lists ────────────────────────────────────────────────
    return _VarEntry(
      key: key,
      nodeLabel: nodeLabel,
      preview: _previewValue(v),
      typeBadge: _typeLabel(v),
    );
  }

  static String? _binaryEmoji(String key) {
    final k = key.toLowerCase();
    if (k.contains('image')) return '🖼️';
    if (k.contains('audio') || k.contains('audioBytes')) return '🎵';
    if (k.contains('video')) return '🎬';
    return '📦';
  }

  static String _previewValue(dynamic v) {
    if (v == null) return 'null';
    if (v is String) return v.length > 48 ? '${v.substring(0, 48)}…' : v;
    if (v is Map) return '{${v.length} keys}';
    if (v is List) return '[${v.length} items]';
    final s = v.toString();
    return s.length > 48 ? '${s.substring(0, 48)}…' : s;
  }

  static String _typeLabel(dynamic v) {
    if (v == null) return 'null';
    if (v is String) return 'str';
    if (v is int) return 'int';
    if (v is double) return 'f64';
    if (v is bool) return 'bool';
    if (v is Map) return 'obj';
    if (v is List) return 'arr';
    return 'any';
  }
}
