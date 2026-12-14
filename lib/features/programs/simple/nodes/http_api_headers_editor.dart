import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';

import '../simple_graph.dart';
import '../simple_graph_provider.dart';
import '../components/context_var_send_section.dart';

import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// A single header entry (key + optional value) with a type (public/private).
class _HeaderEntry {
  final TextEditingController keyController;
  final TextEditingController valueController;
  final bool isPrivate;

  _HeaderEntry({required this.isPrivate, String key = '', String value = ''})
    : keyController = TextEditingController(text: key),
      valueController = TextEditingController(text: value);

  void dispose() {
    keyController.dispose();
    valueController.dispose();
  }
}

/// Widget that renders dynamic, editable header key-value pairs for an HTTP API node.
///
/// Two header types:
///   - **Public**: key + value – both are stored and exported when the program
///     is shared/installed by another user.
///   - **Private**: key only – only the header name is sent to the server; the
///     value is kept in the Keychain / Keystore ([MiniAppNodeSecrets]) so
///     secrets (tokens, API keys, etc.) are never shared.
///
/// Data shape in `node.config`:
///   - `config['headers']`        → `Map<String, String>` (public headers)
///   - `config['privateHeaders']` → `List<String>`        (private header *keys*)
///   - `config['attachImage']`    → bool (default false)  (attach upstream image bytes)
///   - `config['attachAudio']`    → bool (default false)  (attach upstream audio bytes)
class HttpApiHeadersEditor extends ConsumerStatefulWidget {
  final SimpleNode node;
  final String programId;

  const HttpApiHeadersEditor({
    super.key,
    required this.node,
    required this.programId,
  });

  @override
  ConsumerState<HttpApiHeadersEditor> createState() =>
      _HttpApiHeadersEditorState();
}

class _HttpApiHeadersEditorState extends ConsumerState<HttpApiHeadersEditor>
    with SingleTickerProviderStateMixin {
  late List<_HeaderEntry> _entries;

  /// Held so a pending save can still run from [dispose], where `ref` cannot
  /// be used.
  late final SimpleGraphNotifier _graph;

  /// Saves typing after a short pause; [_flushSave] runs it at once.
  Timer? _saveTimer;

  bool _isHeadersExpanded = true;
  late AnimationController _expandController;
  late Animation<double> _expandAnimation;

  // ── colours ────────────────────────────────────────────────────────────────

  Color get _surface => ProgramTheme.headersEditorBgLight;

  Color get _border => Colors.black.withValues(alpha: 0.10);

  Color get _labelColor => SimpleProgramTheme.editorAccent(context);

  Color get _inputBg => Colors.white;

  Color get _inputBorder => Colors.black.withValues(alpha: 0.15);

  Color get _hintColor => Colors.black.withValues(alpha: 0.35);

  Color get _textColor => ProgramTheme.textPrimary(context);

  // ── lifecycle ───────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _graph = ref.read(simpleGraphProvider(widget.programId).notifier);
    _entries = _buildEntries(widget.node);
    unawaited(_loadStoredPrivateValues());

    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.fastOutSlowIn,
    );

    if (_isHeadersExpanded) {
      _expandController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(HttpApiHeadersEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.node.id != widget.node.id) {
      _saveTimer?.cancel();
      _disposeEntries();
      _entries = _buildEntries(widget.node);
      unawaited(_loadStoredPrivateValues());
    }
  }

  @override
  void dispose() {
    // Leaving the step (back, Apply) keeps what was typed.
    _flushSave();
    _expandController.dispose();
    _disposeEntries();
    super.dispose();
  }

  void _disposeEntries() {
    for (final e in _entries) {
      e.dispose();
    }
    _entries = [];
  }

  List<_HeaderEntry> _buildEntries(SimpleNode node) {
    final entries = <_HeaderEntry>[];
    final public = node.config['headers'];
    if (public is Map) {
      for (final kv in public.entries) {
        entries.add(
          _HeaderEntry(
            isPrivate: false,
            key: kv.key.toString(),
            value: kv.value.toString(),
          ),
        );
      }
    }
    final private = node.config['privateHeaders'];
    final localPrivate = node.config['localPrivateHeaders'] as Map? ?? {};
    if (private is List) {
      for (final k in private) {
        final keyStr = k.toString();
        final valueStr = localPrivate[keyStr]?.toString() ?? '';
        entries.add(
          _HeaderEntry(isPrivate: true, key: keyStr, value: valueStr),
        );
      }
    }
    return entries;
  }

  /// Fills private values the config does not carry (it never does after a
  /// reload from the server) from the Keychain / Keystore copy.
  Future<void> _loadStoredPrivateValues() async {
    final nodeId = widget.node.id;
    final stored = await MiniAppNodeSecrets.readPrivateHeaders(
      widget.programId,
      nodeId,
    );
    if (stored.isEmpty || !mounted || widget.node.id != nodeId) {
      return;
    }
    setState(() {
      for (final e in _entries) {
        if (!e.isPrivate || e.valueController.text.isNotEmpty) {
          continue;
        }
        final value = stored[e.keyController.text.trim()];
        if (value != null) {
          e.valueController.text = value;
        }
      }
    });
  }

  // ── save headers ───────────────────────────────────────────────────────────

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  /// Saves a pending edit now (keyboard Done, a tap elsewhere such as Run,
  /// leaving the step).
  void _flushSave() {
    if (_saveTimer?.isActive != true) {
      return;
    }
    _saveTimer!.cancel();
    _save();
  }

  void _save() {
    _saveTimer?.cancel();
    final publicMap = <String, String>{};
    final privateKeys = <String>[];
    final localPrivateMap = <String, String>{};
    for (final e in _entries) {
      final key = e.keyController.text.trim();
      if (key.isEmpty) continue;
      if (e.isPrivate) {
        privateKeys.add(key);
        localPrivateMap[key] = e.valueController.text;
      } else {
        publicMap[key] = e.valueController.text;
      }
    }
    unawaited(
      MiniAppNodeSecrets.writePrivateHeaders(
        widget.programId,
        widget.node.id,
        localPrivateMap,
        // Sent only to this host; a different URL at run time is refused.
        url: widget.node.config[MiniAppNodeSecrets.urlKey]?.toString(),
      ),
    );
    // The values stay in this session's config for runs; they are stripped
    // from everything sent to the server.
    _graph.updateNode(widget.node.id, {
      'config': {
        'headers': publicMap,
        'privateHeaders': privateKeys,
        MiniAppNodeSecrets.privateHeadersKey: localPrivateMap,
      },
    });
  }

  // ── mutations ──────────────────────────────────────────────────────────────

  void _addEntry({required bool isPrivate}) {
    setState(() {
      _entries.add(_HeaderEntry(isPrivate: isPrivate));
    });
  }

  void _removeEntry(int index) {
    setState(() {
      _entries[index].dispose();
      _entries.removeAt(index);
    });
    _save();
  }

  void _toggleHeaders() {
    setState(() {
      _isHeadersExpanded = !_isHeadersExpanded;
      if (_isHeadersExpanded) {
        _expandController.forward();
      } else {
        _expandController.reverse();
      }
    });
  }

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Headers card ──────────────────────────────────────────────────────
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // section header
              InkWell(
                onTap: _toggleHeaders,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 14, color: _labelColor),
                      const SizedBox(width: 6),
                      Text(
                        'HEADERS',
                        style: SimpleProgramTheme.contextPanelHeader(
                          context,
                          color: _labelColor,
                        ),
                      ),
                      const Spacer(),
                      if (_entries.isNotEmpty)
                        Text(
                          '${_entries.length} header${_entries.length == 1 ? '' : 's'}',
                          style: SimpleProgramTheme.headersEditorHint(context)
                              .copyWith(color: _hintColor),
                        ),
                      const SizedBox(width: 8),
                      AnimatedRotation(
                        turns: _isHeadersExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 250),
                        child: Icon(
                          Icons.expand_more,
                          size: 18,
                          color: _hintColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // expandable list
              SizeTransition(
                sizeFactor: _expandAnimation,
                alignment: AlignmentDirectional.topStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Divider(color: _border, height: 1),
                    // rows
                    if (_entries.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Text(
                          'No headers added yet',
                          style: SimpleProgramTheme.headersEditorHint(context)
                              .copyWith(
                                color: _hintColor,
                                fontStyle: FontStyle.italic,
                              ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _entries.length,
                        separatorBuilder: (_, _) =>
                            Divider(color: _border, height: 1),
                        itemBuilder: (ctx, i) => _buildHeaderRow(ctx, theme, i),
                      ),
                    // column labels
                    if (_entries.isNotEmpty) ...[
                      Divider(color: _border, height: 1),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Key',
                                style:
                                    SimpleProgramTheme.headersEditorHint(
                                      context,
                                    ).copyWith(
                                      color: _hintColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                'Value',
                                style:
                                    SimpleProgramTheme.headersEditorHint(
                                      context,
                                    ).copyWith(
                                      color: _hintColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            const SizedBox(width: 28),
                          ],
                        ),
                      ),
                    ],
                    // add buttons
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                      child: Row(
                        children: [
                          _AddHeaderButton(
                            label: '+ Public',
                            tooltip: 'Add a public header (key + value shared on install)',
                            color: ProgramTheme.success,
                            onTap: () => _addEntry(isPrivate: false),
                          ),
                          const SizedBox(width: 10),
                          _AddHeaderButton(
                            label: '+ Private',
                            tooltip: 'Add a private header (only key shared – value stays local)',
                            color: ProgramTheme.warning,
                            onTap: () => _addEntry(isPrivate: true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ── Context variables card ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
          child: ContextVarSendSection(
            programId: widget.programId,
            node: widget.node,
            accentColor: ProgramTheme.textPrimary(context),
            footnote: 'Binary fields (image, audio) are sent as multipart\nonly with POST / PUT / PATCH methods.',
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderRow(BuildContext context, ThemeData theme, int index) {
    final entry = _entries[index];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _TypeBadge(isPrivate: entry.isPrivate),
          const SizedBox(width: 8),
          Expanded(
            child: _HeaderTextField(
              controller: entry.keyController,
              hint: 'Header name',
              inputBg: _inputBg,
              inputBorder: _inputBorder,
              textColor: _textColor,
              hintColor: _hintColor,
              onEditingComplete: _save,
              onChanged: (_) => _scheduleSave(),
              onTapOutside: _flushSave,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _HeaderTextField(
              controller: entry.valueController,
              hint: entry.isPrivate ? 'Secret value (local only)' : 'Value',
              inputBg: _inputBg,
              inputBorder: _inputBorder,
              textColor: entry.isPrivate ? ProgramTheme.warning : _textColor,
              hintColor: entry.isPrivate
                  ? ProgramTheme.warning.withValues(alpha: 0.5)
                  : _hintColor,
              onEditingComplete: _save,
              onChanged: (_) => _scheduleSave(),
              onTapOutside: _flushSave,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () => _removeEntry(index),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.delete_outline,
                size: 17,
                color: ProgramTheme.error.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Supporting widgets ─────────────────────────────────────────────────────────

class _TypeBadge extends StatelessWidget {
  final bool isPrivate;

  const _TypeBadge({required this.isPrivate});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: isPrivate ? 'Private header' : 'Public header',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: (isPrivate ? ProgramTheme.warning : ProgramTheme.success)
              .withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: (isPrivate ? ProgramTheme.warning : ProgramTheme.success)
                .withValues(alpha: 0.5),
          ),
        ),
        child: Text(
          isPrivate ? '🔒' : '🌐',
          style: SimpleProgramTheme.sectionCaption(context),
        ),
      ),
    );
  }
}

class _HeaderTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final Color inputBg;
  final Color inputBorder;
  final Color textColor;
  final Color hintColor;
  final VoidCallback onEditingComplete;
  final ValueChanged<String> onChanged;
  final VoidCallback onTapOutside;

  const _HeaderTextField({
    required this.controller,
    required this.hint,
    required this.inputBg,
    required this.inputBorder,
    required this.textColor,
    required this.hintColor,
    required this.onEditingComplete,
    required this.onChanged,
    required this.onTapOutside,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: SimpleProgramTheme.nodeEditorFieldText(context),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: SimpleProgramTheme.nodeEditorFieldHint(
          context,
          hintColor: hintColor,
        ).copyWith(fontStyle: FontStyle.italic),
        filled: true,
        fillColor: inputBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(
            color: SimpleProgramTheme.fieldBorder(context),
            width: 1.5,
          ),
        ),
        isDense: true,
      ),
      onEditingComplete: onEditingComplete,
      onChanged: onChanged,
      onTapOutside: (_) {
        onTapOutside();
        FocusManager.instance.primaryFocus?.unfocus();
      },
    );
  }
}

class _AddHeaderButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _AddHeaderButton({
    required this.label,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Text(
            label,
            style: SimpleProgramTheme.headersEditorLabel(
              context,
              accent: color,
            ),
          ),
        ),
      ),
    );
  }
}
