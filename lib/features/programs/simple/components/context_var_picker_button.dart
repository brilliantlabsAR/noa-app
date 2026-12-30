import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';

import '../constants/node_output_keys.dart';
import 'node_models.dart';

import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/guided/widgets/guided_upstream_run_prompt.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/widgets/candy/candy.dart';

/// What type of data a field accepts.
/// Used to filter the context-variable picker to only show compatible values.
enum ContextVarDataType {
  /// Show everything (default — no filter).
  any,

  /// Only show string / text values.
  text,

  // Only show image byte values (Uint8List / List<int> / Map with imageBytes).
  image,

  // Only show audio byte values (Uint8List / List<int> / Map with audioBytes).
  audio,
}

/// Returns true when [value] matches [type].
/// Returns true when [value] is a candidate for the given [type].
///
/// Maps always return true — the user may drill into them to find the
/// typed value within nested fields. Only leaf scalars/bytes are filtered.
bool _matchesType(dynamic value, ContextVarDataType type) {
  if (type == ContextVarDataType.any) return true;

  // Maps: always show — user needs to navigate in to find typed leaves.
  // We can't know without deep inspection whether a nested key will match.
  if (value is Map) {
    return true;
  }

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

/// Collects upstream execution results for [node] in [programId], keyed by
/// a unique display name (label with optional short-id suffix for duplicates).
///
/// Shared by both [ContextVarPickerButton] and [ContextSlotField] so the
/// picker logic stays in one place.
Map<String, dynamic> _collectUpstream(
  String programId,
  SimpleNode node,
  WidgetRef ref,
) {
  final graph = ref.read(simpleGraphProvider(programId));
  final executionResults = ref.read(simpleExecutionResultsProvider);
  final order = graph.topologicalOrder;
  final myIndex = order.indexOf(node.id);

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
    }
  }
  return upstream;
}

// ─── ContextVarPickerButton ────────────────────────────────────────────────

/// A small icon button (⚡) that opens a bottom sheet to browse upstream
/// execution results and insert a `{{dotted.path}}` template for any scalar,
/// even deeply nested inside JSON objects or arrays.
///
/// Pass [dataType] to restrict the picker to only items of the given type
/// (e.g. `ContextVarDataType.image` for image byte fields).
class ContextVarPickerButton extends ConsumerWidget {
  final String programId;
  final SimpleNode node;
  final void Function(String template) onInsert;
  final Color? iconColor;
  final double iconSize;
  final ContextVarDataType dataType;

  const ContextVarPickerButton({
    super.key,
    required this.programId,
    required this.node,
    required this.onInsert,
    this.iconColor,
    this.iconSize = 16,
    this.dataType = ContextVarDataType.any,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accentColor = iconColor ?? SimpleProgramTheme.editorAccent(context);

    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => _showPicker(context, ref),
      child: Tooltip(
        message: 'Insert context variable',
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(Icons.bolt_rounded, size: iconSize, color: accentColor),
        ),
      ),
    );
  }

  void _showPicker(BuildContext context, WidgetRef ref) {
    final upstream = _collectUpstream(programId, node, ref);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _NestedPickerSheet(
        programId: programId,
        node: node,
        upstream: upstream,
        dataType: dataType,
        onInsert: (template) {
          onInsert(template);
          Navigator.of(context).pop();
        },
      ),
    );
  }
}

// ─── ContextSlotDropdown ──────────────────────────────────────────────────

class ContextSlotDropdown extends ConsumerStatefulWidget {
  final String programId;
  final SimpleNode node;
  final String fieldName;
  final String? currentValue;
  final ContextVarDataType dataType;
  final void Function(String value) onChanged;
  final VoidCallback? onClear;
  final bool compactTypography;
  final String? emptyHint;

  const ContextSlotDropdown({
    super.key,
    required this.programId,
    required this.node,
    required this.fieldName,
    required this.onChanged,
    this.currentValue,
    this.dataType = ContextVarDataType.any,
    this.onClear,
    this.compactTypography = false,
    this.emptyHint,
  });

  @override
  ConsumerState<ContextSlotDropdown> createState() =>
      _ContextSlotDropdownState();
}

class _ContextSlotDropdownState extends ConsumerState<ContextSlotDropdown> {
  /// Local copy of the selected value so we can update UI instantly when the
  /// user taps × without waiting for the parent to call setState.
  late String? _localValue;

  @override
  void initState() {
    super.initState();
    _localValue = widget.currentValue;
  }

  @override
  void didUpdateWidget(ContextSlotDropdown old) {
    super.didUpdateWidget(old);
    // Accept incoming value from parent (e.g. auto-fill moved the value).
    if (widget.currentValue != old.currentValue) {
      _localValue = widget.currentValue;
    }
  }

  TextStyle _valueTextStyle(BuildContext context) =>
      SimpleProgramTheme.nodeFieldInput(
        context,
        compact: widget.compactTypography,
      );

  TextStyle _mutedTextStyle(BuildContext context) =>
      SimpleProgramTheme.nodeFieldHint(
        context,
        compact: widget.compactTypography,
      );

  /// Closed dropdown: icon + label only (no template path).
  Widget _buildSelectedDropdownRow(
    SlotOption opt,
    TextStyle valueStyle, {
    String? labelOverride,
  }) {
    return SizedBox(
      width: double.infinity,
      child: Row(
        children: [
          Icon(opt.icon, size: 16, color: opt.color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              labelOverride ?? opt.label,
              style: valueStyle,
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  /// Dropdown menu row: readable label + template (fits menu item height).
  Widget _buildDropdownOptionRow(SlotOption opt, TextStyle valueStyle) {
    return Tooltip(
      message: '${opt.label}\n${opt.template}',
      waitDuration: const Duration(milliseconds: 400),
      child: SizedBox(
        width: double.infinity,
        height: 68,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(opt.icon, size: 15, color: opt.color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      opt.label,
                      style: valueStyle.copyWith(fontSize: 12, height: 1.2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.only(left: 23),
                child: Text(
                  opt.template,
                  maxLines: 2,
                  overflow: TextOverflow.fade,
                  softWrap: true,
                  style: SimpleProgramTheme.varTokenBadge(
                    context,
                    accentColor: opt.color,
                  ).copyWith(height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  EdgeInsets get _slotContentPadding => EdgeInsets.symmetric(
    horizontal: 12,
    vertical: widget.compactTypography ? 10 : 14,
  );

  @override
  Widget build(BuildContext context) {
    final valueStyle = _valueTextStyle(context);
    final mutedStyle = _mutedTextStyle(context);
    final options = _buildSlotOptions(
      widget.programId,
      widget.node,
      widget.dataType,
      ref,
    );
    final hasValue = _localValue != null && _localValue!.isNotEmpty;

    // Resolve human-readable display label for the currently selected value.
    String? displayLabel;
    if (hasValue) {
      displayLabel =
          options.where((o) => o.template == _localValue).firstOrNull?.label ??
          _rawToLabel(_localValue!);
    }

    // When there are no upstream options but we have a stale value, the
    // DropdownButton overlay blocks the X clear icon hit area. Render a plain
    // row instead so the clear button is always tappable.
    if (options.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GuidedUpstreamRunPrompt(
            programId: widget.programId,
            node: widget.node,
            dataType: widget.dataType,
            currentValue: _localValue,
            compact: true,
          ),
          InputDecorator(
            decoration: CandyStyle.decorate(
              InputDecoration(
                prefixIcon: const Icon(Icons.bolt_rounded, size: 18),
                contentPadding: _slotContentPadding,
                suffixIcon: hasValue && widget.onClear != null
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() => _localValue = '');
                          widget.onClear!();
                        },
                        child: const Tooltip(
                          message: 'Clear',
                          child: Icon(Icons.close_rounded, size: 18),
                        ),
                      )
                    : null,
              ),
            ),
            isEmpty: !hasValue,
            child: Text(
              hasValue
                  ? _rawToLabel(_localValue!)
                  : (widget.emptyHint ?? GuidedUiStrings.noUpstreamOutputYet),
              style: mutedStyle,
              softWrap: true,
            ),
          ),
        ],
      );
    }

    // When the current value isn't in the options list (e.g. the program hasn't
    // been run yet so the static fallback doesn't include the dot-notation path
    // the user already picked, like {{time.body.datetime}}), show the value as
    // plain text rather than the dropdown hint — so the user always sees what's set.
    final valueInOptions =
        hasValue && options.any((o) => o.template == _localValue);
    if (hasValue && !valueInOptions) {
      return InputDecorator(
        decoration: CandyStyle.decorate(
          InputDecoration(
            prefixIcon: const Icon(Icons.bolt_rounded, size: 18),
            contentPadding: _slotContentPadding,
            suffixIcon: widget.onClear != null
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => _localValue = '');
                      widget.onClear!();
                    },
                    child: const Tooltip(
                      message: 'Clear',
                      child: Icon(Icons.close_rounded, size: 18),
                    ),
                  )
                : null,
          ),
        ),
        isEmpty: false,
        child: Tooltip(
          message: _localValue ?? '',
          child: Text(
            displayLabel ?? _rawToLabel(_localValue!),
            style: valueStyle,
            softWrap: true,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GuidedUpstreamRunPrompt(
          programId: widget.programId,
          node: widget.node,
          dataType: widget.dataType,
          currentValue: _localValue,
          compact: true,
        ),
        InputDecorator(
          decoration: CandyStyle.decorate(
            InputDecoration(
              suffixIcon: hasValue && widget.onClear != null
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        setState(() => _localValue = '');
                        widget.onClear!();
                      },
                      tooltip: 'Clear',
                    )
                  : null,
              contentPadding: _slotContentPadding,
            ),
          ),
          isEmpty: !hasValue,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: valueInOptions ? _localValue : null,
              isExpanded: true,
              itemHeight: 68,
              menuMaxHeight: 420,
              hint: Row(
                children: [
                  Icon(
                    Icons.bolt_rounded,
                    size: 16,
                    color: Theme.of(context).hintColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Select source\u2026',
                      style: mutedStyle,
                      softWrap: true,
                    ),
                  ),
                ],
              ),
              items: [
                for (final opt in options)
                  DropdownMenuItem<String>(
                    value: opt.template,
                    child: _buildDropdownOptionRow(opt, valueStyle),
                  ),
              ],
              selectedItemBuilder: (_) => [
                for (final opt in options)
                  Tooltip(
                    message: opt.template,
                    child: _buildSelectedDropdownRow(
                      opt,
                      valueStyle,
                      labelOverride: opt.template == _localValue
                          ? displayLabel
                          : null,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value == null) {
                  return;
                }
                setState(() => _localValue = value);
                widget.onChanged(value);
              },
            ),
          ),
        ),
      ],
    );
  }

  /// Converts a flat `{{key}}` to a readable label; falls back to raw string.
  String _rawToLabel(String raw) {
    final m = RegExp(r'^\{\{(.+?)\}\}$').firstMatch(raw);
    if (m == null) {
      return raw;
    }
    // Strip trailing namespace suffix (_2, _3, …) so namespaced keys like
    // 'imageBytes_2' resolve the same as the stock 'imageBytes'.
    final innerKey = m.group(1)!;
    final baseKey = innerKey.replaceFirst(RegExp(r'_\d+$'), '');
    return switch (baseKey) {
      NodeOutputKeys.imageBytes => 'image',
      NodeOutputKeys.audioBytes => 'audio',
      NodeOutputKeys.noaResult => 'Noa AI → result',
      NodeOutputKeys.transcript => 'transcript',
      NodeOutputKeys.response => 'HTTP → response',
      NodeOutputKeys.editedImage => 'AI Edit → image',
      NodeOutputKeys.translatedText => 'Translate → text',
      NodeOutputKeys.displayResult => 'display result',
      _ => innerKey,
    };
  }
}

/// Builds [SlotOption]s by scanning upstream nodes.
///
/// **Dynamic mode** (text / any slots, node has a live execution result):
/// Reads [simpleExecutionResultsProvider] and recursively enumerates every
/// scalar leaf path up to [_slotMaxFlatDepth] levels, producing options like
/// `{{time.body.datetime}}`.  This way the dropdown shows real data keys from
/// the last run rather than just the top-level saveAs variable.
///
/// **Static mode** (image / audio slots, or no run yet):
/// Falls back to the static NodeDisplayRegistry outputKeys so options are
/// still shown before the first program run.
List<SlotOption> _buildSlotOptions(
  String programId,
  SimpleNode node,
  ContextVarDataType dataType,
  WidgetRef ref,
) {
  final graph = ref.watch(simpleGraphProvider(programId));
  final order = graph.topologicalOrder;
  final myIndex = order.indexOf(node.id);
  if (myIndex <= 0) {
    return [];
  }

  // For text/any slots we read live results so we can expand nested paths.
  // We use ref.read here (not watch) — the Dropdown widget is rebuilt by the
  // parent whenever results change via ref.watch(simpleExecutionResultsProvider).
  final executionResults =
      (dataType == ContextVarDataType.text ||
          dataType == ContextVarDataType.any)
      ? ref.watch(simpleExecutionResultsProvider)
      : const <String, dynamic>{};

  final options = <SlotOption>[];
  final seen = <String>{};

  for (int i = myIndex - 1; i >= 0; i--) {
    final candidateNode = graph.byId[order[i]];
    if (candidateNode == null) {
      continue;
    }

    final lookupId = _resolveRegistryId(candidateNode);
    final info = NodeDisplayRegistry.getNodeInfo(lookupId);
    if (info == null || info.outputKeys.isEmpty) {
      continue;
    }

    final nodeLabel = candidateNode.label.isNotEmpty
        ? candidateNode.label
        : info.displayName;

    final saveAsKey = candidateNode.config['saveAs']?.toString();

    // ── Dynamic expansion from live result (text / any slots only) ──────────
    final liveResult = executionResults[candidateNode.id];
    if (liveResult != null &&
        (liveResult is Map || liveResult is List) &&
        saveAsKey != null &&
        saveAsKey.isNotEmpty) {
      // Flatten all scalar leaf paths from the live result.
      final expanded = _expandSlotPaths(
        saveAs: saveAsKey,
        data: liveResult,
        dataType: dataType,
        icon: info.icon,
        color: info.accentColor,
        nodeLabel: nodeLabel,
      );
      for (final opt in expanded) {
        if (seen.contains(opt.template)) continue;
        seen.add(opt.template);
        options.add(opt);
      }
      // Always include the top-level whole-result option at the bottom.
      final wholeTemplate = '{{$saveAsKey}}';
      if (!seen.contains(wholeTemplate)) {
        seen.add(wholeTemplate);
        options.add(
          SlotOption(
            label: '$nodeLabel (full result)',
            template: wholeTemplate,
            icon: info.icon,
            color: info.accentColor,
          ),
        );
      }
      continue;
    }

    // ── Static fallback (no live result yet, or image/audio slots) ───────────
    final effectiveKeys = (saveAsKey != null && saveAsKey.isNotEmpty)
        ? [saveAsKey]
        : info.outputKeys;

    for (final key in effectiveKeys) {
      final baseKey = (saveAsKey != null && saveAsKey.isNotEmpty)
          ? info.primaryOutputKey
          : key;
      if (!_keyMatchesType(baseKey, dataType)) {
        continue;
      }
      final template = NodeDisplayRegistry.slotTemplate(key);
      if (seen.contains(template)) {
        continue;
      }
      seen.add(template);

      final keyLabel = NodeDisplayRegistry.slotLabel(
        info.copyWithDisplayName(nodeLabel),
        (saveAsKey != null) ? info.primaryOutputKey : key,
      );
      options.add(
        SlotOption(
          label: keyLabel,
          template: template,
          icon: info.icon,
          color: info.accentColor,
        ),
      );
    }
  }
  return options;
}

// ── _expandSlotPaths ─────────────────────────────────────────────────────────
//
// Recursively enumerates scalar leaf paths from [data].
// Returns a flat list of [SlotOption]s with dot-notation templates.
// ─────────────────────────────────────────────────────────────────────────────

const int _slotMaxFlatDepth = 3;

const Set<String> _slotBinaryKeys = {
  'imageBytes',
  'audioBytes',
  'image',
  'audio',
  'multipart',
};

List<SlotOption> _expandSlotPaths({
  required String saveAs,
  required dynamic data,
  required ContextVarDataType dataType,
  required IconData icon,
  required Color color,
  required String nodeLabel,
  String pathSuffix = '',
  String labelSuffix = '',
  int depth = 0,
}) {
  if (depth >= _slotMaxFlatDepth) return [];
  final results = <SlotOption>[];

  if (data is Map) {
    for (final entry in data.entries) {
      final key = entry.key.toString();
      if (_slotBinaryKeys.contains(key)) continue;
      final childPath = pathSuffix.isEmpty ? key : '$pathSuffix.$key';
      final childLabel = labelSuffix.isEmpty ? key : '$labelSuffix → $key';
      final child = entry.value;

      if (child is Map || child is List) {
        // Recurse first, then add the intermediate node below the leaves.
        final children = _expandSlotPaths(
          saveAs: saveAs,
          data: child,
          dataType: dataType,
          icon: icon,
          color: color,
          nodeLabel: nodeLabel,
          pathSuffix: childPath,
          labelSuffix: childLabel,
          depth: depth + 1,
        );
        results.addAll(children);
        // If the intermediate map/list had children we recognise, also offer
        // the map itself (e.g. {{time.body}} to embed the whole JSON object).
        if (children.isNotEmpty &&
            (dataType == ContextVarDataType.text ||
                dataType == ContextVarDataType.any)) {
          results.add(
            SlotOption(
              label: '$nodeLabel → $childLabel',
              template: '{{$saveAs.$childPath}}',
              icon: icon,
              color: color,
            ),
          );
        }
      } else if (_leafMatchesSlotType(child, dataType)) {
        results.add(
          SlotOption(
            label: '$nodeLabel → $childLabel',
            template: '{{$saveAs.$childPath}}',
            icon: icon,
            color: color,
          ),
        );
      }
    }
  } else if (data is List) {
    final cap = data.length > 5 ? 5 : data.length;
    for (int i = 0; i < cap; i++) {
      final childPath = pathSuffix.isEmpty ? '$i' : '$pathSuffix.$i';
      final childLabel = labelSuffix.isEmpty ? '[$i]' : '$labelSuffix → [$i]';
      final child = data[i];
      if (child is Map || child is List) {
        results.addAll(
          _expandSlotPaths(
            saveAs: saveAs,
            data: child,
            dataType: dataType,
            icon: icon,
            color: color,
            nodeLabel: nodeLabel,
            pathSuffix: childPath,
            labelSuffix: childLabel,
            depth: depth + 1,
          ),
        );
      } else if (_leafMatchesSlotType(child, dataType)) {
        results.add(
          SlotOption(
            label: '$nodeLabel → $childLabel',
            template: '{{$saveAs.$childPath}}',
            icon: icon,
            color: color,
          ),
        );
      }
    }
  }
  return results;
}

/// True when a leaf value in a live result map is usable for [dataType].
bool _leafMatchesSlotType(dynamic value, ContextVarDataType dataType) {
  if (value == null) return false;
  return switch (dataType) {
    ContextVarDataType.text || ContextVarDataType.any =>
      (value is String && value.isNotEmpty) || value is num || value is bool,
    ContextVarDataType.image =>
      value is Uint8List || (value is List && value.isNotEmpty),
    ContextVarDataType.audio =>
      value is Uint8List || (value is List && value.isNotEmpty),
  };
}

/// Returns the registry idName for a potentially sub-typed deviceControl node.
String _resolveRegistryId(SimpleNode node) {
  if (node.type != 'deviceControl') return node.type;
  return switch (node.config['category'] as String? ?? 'display') {
    'camera' => 'camera',
    'microphone' => 'microphone',
    'imu' => 'imu',
    _ => 'deviceControl',
  };
}

/// Returns true when [outputKey] is compatible with the requested [dataType].
bool _keyMatchesType(String outputKey, ContextVarDataType dataType) {
  // Binary blob keys are ONLY valid in dedicated image/audio slots.
  // For `any` and `text` slots, hide them — they can't be meaningfully
  // embedded as a text template path.
  const binaryKeys = {
    NodeOutputKeys.imageBytes,
    NodeOutputKeys.editedImage,
    NodeOutputKeys.audioBytes,
  };

  if (dataType == ContextVarDataType.any) {
    return !binaryKeys.contains(outputKey);
  }
  if (dataType == ContextVarDataType.image) {
    return outputKey == NodeOutputKeys.imageBytes ||
        outputKey == NodeOutputKeys.editedImage;
  }
  if (dataType == ContextVarDataType.audio) {
    return outputKey == NodeOutputKeys.audioBytes ||
        outputKey == NodeOutputKeys.transcript;
  }
  if (dataType == ContextVarDataType.text) {
    return !binaryKeys.contains(outputKey);
  }
  return true;
}

// ─── Sheet ────────────────────────────────────────────────────────────────────

class _NestedPickerSheet extends ConsumerStatefulWidget {
  final String programId;
  final SimpleNode node;
  final Map<String, dynamic> upstream;
  final void Function(String template) onInsert;
  final ContextVarDataType dataType;

  const _NestedPickerSheet({
    required this.programId,
    required this.node,
    required this.upstream,
    required this.onInsert,
    this.dataType = ContextVarDataType.any,
  });

  @override
  ConsumerState<_NestedPickerSheet> createState() => _NestedPickerSheetState();
}

class _NestedPickerSheetState extends ConsumerState<_NestedPickerSheet> {
  /// Navigation breadcrumb: each entry is a (label, path-segment, data) tuple.
  /// Root level has the full upstream map.
  final List<_Crumb> _stack = [];

  @override
  void initState() {
    super.initState();
    // Seed with the full upstream map as root
    _stack.add(_Crumb(label: 'Variables', segment: '', data: widget.upstream));
  }

  _Crumb get _current => _stack.last;

  void _pushInto(String segment, dynamic data) {
    setState(() {
      _stack.add(_Crumb(label: segment, segment: segment, data: data));
    });
  }

  void _pop() {
    if (_stack.length > 1) {
      setState(() => _stack.removeLast());
    }
  }

  /// Build the full dot-path from root for a leaf key.
  String _buildTemplate(String leafKey) {
    // Stack[0] is root (no segment). Stack[1..] are path segments.
    final parts = _stack.skip(1).map((c) => c.segment).toList();
    parts.add(leafKey);
    return '{{${parts.join('.')}}}';
  }

  @override
  Widget build(BuildContext context) {
    final surface = SimpleProgramTheme.editorSurface(context);
    final borderColor = Colors.black.withValues(alpha: 0.08);
    final accentColor = SimpleProgramTheme.editorAccent(context);
    final textColor = ProgramTheme.textPrimary(context);
    final hintColor = Colors.black.withValues(alpha: 0.45);

    // Collect entries from current level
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
          // Handle bar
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

          if (_stack.length == 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: GuidedUpstreamRunPrompt(
                programId: widget.programId,
                node: widget.node,
                dataType: widget.dataType,
                compact: true,
              ),
            ),

          // Header row with back button + breadcrumb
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
                            style:
                                SimpleProgramTheme.overlayVarKey(
                                  context,
                                  color: i == _stack.length - 1
                                      ? accentColor
                                      : hintColor,
                                ).copyWith(
                                  fontSize: i == _stack.length - 1 ? 10 : 9,
                                  fontWeight: i == _stack.length - 1
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  letterSpacing: 0.5,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                // Type filter badge
                if (widget.dataType != ContextVarDataType.any) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: accentColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      widget.dataType.name.toUpperCase(),
                      style: SimpleProgramTheme.varTokenBadge(
                        context,
                        accentColor: accentColor,
                      ).copyWith(fontSize: 7),
                    ),
                  ),
                ],
                const SizedBox(width: 4),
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
                    ? GuidedUiStrings.noUpstreamOutputYet
                    : 'Empty collection.',
                textAlign: TextAlign.center,
                style: SimpleProgramTheme.contextPanelEmpty(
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
                itemBuilder: (ctx, idx) => _buildRow(
                  context,
                  entries[idx],
                  textColor,
                  hintColor,
                  accentColor,
                  borderColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<_Entry> _buildEntries(dynamic data) {
    final list = <_Entry>[];
    if (data is Map) {
      for (final kv in data.entries) {
        final k = kv.key.toString();
        final v = kv.value;
        if (v is List && v.length > 500) {
          continue;
        } // skip large binary
        // At root level, apply type filtering (don't filter when drilling in)
        if (_stack.length == 1 && widget.dataType != ContextVarDataType.any) {
          if (!_matchesType(v, widget.dataType)) {
            continue;
          }
        }
        list.add(_Entry(key: k, value: v));
      }
    } else if (data is List) {
      for (int i = 0; i < data.length && i < 200; i++) {
        list.add(_Entry(key: i.toString(), value: data[i]));
      }
    }
    return list;
  }

  Widget _buildRow(
    BuildContext context,
    _Entry entry,
    Color textColor,
    Color hintColor,
    Color accentColor,
    Color borderColor,
  ) {
    final canDrillIn = entry.value is Map || entry.value is List;
    final template = _buildTemplate(entry.key);

    return InkWell(
      onTap: canDrillIn
          ? () => _pushInto(entry.key, entry.value)
          : () => widget.onInsert(template),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: borderColor, width: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              flex: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: accentColor.withValues(alpha: 0.4),
                    width: 1,
                  ),
                ),
                child: Text(
                  canDrillIn ? entry.key : '{{${entry.key}}}',
                  style: SimpleProgramTheme.overlayVarKey(
                    context,
                    color: accentColor,
                  ),
                  softWrap: true,
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Value preview
            Expanded(
              child: Text(
                _previewValue(entry.value),
                style: SimpleProgramTheme.overlayVarValue(
                  context,
                  color: hintColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            // Action icon: drill-in chevron OR insert icon
            if (canDrillIn) ...[
              // Also show insert button for the whole object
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
              Icon(Icons.chevron_right, size: 16, color: accentColor),
            ] else
              Icon(Icons.add_circle_outline, size: 14, color: accentColor),
          ],
        ),
      ),
    );
  }

  String _previewValue(dynamic v) {
    if (v == null) return 'null';
    if (v is String) return v.length > 50 ? '${v.substring(0, 50)}…' : v;
    if (v is Map) return '{${v.length} keys}';
    if (v is List) return '[${v.length} items]';
    final s = v.toString();
    return s.length > 50 ? '${s.substring(0, 50)}…' : s;
  }
}

class _Crumb {
  final String label;
  final String segment;
  final dynamic data;
  const _Crumb({
    required this.label,
    required this.segment,
    required this.data,
  });
}

class _Entry {
  final String key;
  final dynamic value;
  const _Entry({required this.key, required this.value});
}
