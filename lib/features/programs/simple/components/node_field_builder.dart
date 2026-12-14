import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/guided/widgets/guided_upstream_run_prompt.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/simple_execution_results_provider.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

import '../constants/node_field_metadata.dart';
import '../nodes/http_api_headers_editor.dart';
import '../simple_graph.dart';
import 'context_var_picker_button.dart';
import 'node_validator.dart';

/// Callback type for field value changes
typedef FieldChangeCallback = void Function(String fieldName, dynamic value);

/// Dynamic field builder that generates appropriate input widgets based on node schema
class NodeFieldBuilder extends ConsumerWidget {
  final SimpleNode node;
  final FieldChangeCallback onFieldChanged;
  final bool autoSave;
  final EdgeInsets? padding;
  final bool showValidationLabels;
  final bool showOptionalValidators;
  final bool showInlineSuffixValidators;

  /// When false, hides grey "default: …" chips beside field labels.
  final bool showDefaultHints;

  /// Smaller, consistent label/input typography (guided detail screen).
  final bool compactTypography;
  final String? programId;

  const NodeFieldBuilder({
    super.key,
    required this.node,
    required this.onFieldChanged,
    this.autoSave = true,
    this.padding,
    this.showValidationLabels = true,
    this.showOptionalValidators = true,
    this.showInlineSuffixValidators = true,
    this.showDefaultHints = true,
    this.compactTypography = false,
    this.programId,
  });

  TextStyle _labelTextStyle(BuildContext context) =>
      SimpleProgramTheme.nodeFieldLabel(context, compact: compactTypography);

  TextStyle _inputTextStyle(BuildContext context) =>
      SimpleProgramTheme.nodeFieldInput(context, compact: compactTypography);

  TextStyle _hintTextStyle(BuildContext context) =>
      SimpleProgramTheme.nodeFieldHint(context, compact: compactTypography);

  EdgeInsets get _fieldContentPadding => EdgeInsets.symmetric(
    horizontal: 12,
    vertical: compactTypography ? 10 : 14,
  );

  InputDecoration _fieldDecoration(
    BuildContext context, {
    String? hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      border: const OutlineInputBorder(),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 1.5,
        ),
      ),
      contentPadding: _fieldContentPadding,
      hintText: hintText,
      hintStyle: _hintTextStyle(context),
      suffixIcon: suffixIcon,
    );
  }

  /// Human label for stored enum values (e.g. `showText` → `Show text`).
  static String _enumOptionLabel(String fieldName, String value) {
    switch (fieldName) {
      case 'displayAction':
        return switch (value) {
          'showText' || 'show_text' => 'Show text',
          'showRichText' || 'show_rich_text' => 'Show rich text',
          'clear' => 'Clear display',
          _ => value,
        };
      case 'cameraAction':
        return switch (CameraAction.fromString(value)) {
          CameraAction.capture => 'Capture photo',
          CameraAction.autoExpose => 'Auto expose',
          null => value,
        };
      case 'audioAction':
        return switch (AudioAction.fromString(value)) {
          AudioAction.record => 'Record audio',
          AudioAction.play => 'Play audio',
          AudioAction.stop => 'Stop audio',
          null => value,
        };
      case 'quality':
        return switch (value) {
          'VERY_LOW' => 'Very low',
          'LOW' => 'Low',
          'MEDIUM' => 'Medium',
          'HIGH' => 'High',
          'VERY_HIGH' => 'Very high',
          _ => value,
        };
      case 'captureFormat':
        return switch (CaptureFormat.fromString(value)) {
          CaptureFormat.jpeg => 'JPEG',
          CaptureFormat.raw => 'RAW',
          null => value.toUpperCase(),
        };
      case 'method':
        return value.toUpperCase();
      case 'responseType':
        return switch (value.toLowerCase()) {
          'json' => 'JSON',
          'text' => 'Text',
          'binary' => 'Binary',
          _ => value,
        };
      case 'category':
        return switch (DeviceCategory.fromString(value)) {
          DeviceCategory.display => 'Display',
          DeviceCategory.camera => 'Camera',
          DeviceCategory.microphone => 'Microphone',
          DeviceCategory.imu => 'IMU',
          DeviceCategory.battery => 'Battery',
          DeviceCategory.connectivity => 'Connectivity',
          DeviceCategory.location => 'Location',
          null => value,
        };
      default:
        return value.replaceAll('_', ' ');
    }
  }

  /// Fields that are kept in [node.config] for execution but intentionally
  /// hidden from the detail-screen UI. Add any field key here to suppress
  /// it from rendering without removing it from the schema.
  static const Set<String> _uiHiddenFields = {
    'category', // deviceControl category — set by the node type picker, not user-editable here
    NodeFieldKeys.webhookUrl,
    NodeFieldKeys.webhookId,
    NodeFieldKeys.apiKeyId,
  };

  // ── Dynamic sub-key discovery ────────────────────────────────────────────
  //
  // When a node has been run at least once, we inspect its live result and
  // enumerate every scalar leaf up to [_maxFlatDepth] levels deep.  The
  // resulting tokens use dot-notation (`{{saveAs.body.time}}`) which the
  // existing template resolver already handles via _resolveExpression.
  //
  // Before the first run we fall back to _staticSubKeys: a compact table of
  // well-known keys for common node types so the dropdown is not empty.
  // ─────────────────────────────────────────────────────────────────────────

  /// Maximum nesting depth we expand automatically.
  /// Deeper structures are still reachable via the ⚡ bolt picker.
  static const int _maxFlatDepth = 3;

  /// Binary/blob keys to always skip — not useful as text templates.
  static const Set<String> _binaryKeys = {
    'imageBytes', 'audioBytes', 'image', 'audio',
    'multipart', // HTTP metadata flag
  };

  /// Fallback sub-key hints shown before the user has ever run the program.
  /// Map<nodeType, List<(key, humanLabel)>>.
  static const Map<String, List<({String path, String label})>> _staticSubKeys =
      {
        'httpApi': [
          (path: 'body', label: 'body'),
          (path: 'statusCode', label: 'status code'),
          (path: 'status', label: 'status (success/error)'),
          (path: 'rawBody', label: 'raw body'),
          (path: 'headers', label: 'headers'),
        ],
        'n8n': [
          (path: 'body', label: 'body'),
          (path: 'statusCode', label: 'status code'),
          (path: 'status', label: 'status'),
        ],
        'openclaw': [
          (path: 'response', label: 'response'),
          (path: 'status', label: 'status code'),
        ],
        'imu': [
          (path: 'yaw', label: 'yaw'),
          (path: 'pitch', label: 'pitch'),
          (path: 'roll', label: 'roll'),
          (path: 'acceleration', label: 'acceleration'),
          (path: 'gyroscope', label: 'gyroscope'),
        ],
      };

  static List<({String path, String label})> _flattenResult(
    dynamic data, {
    String pathPrefix = '',
    String labelPrefix = '',
    int depth = 0,
  }) {
    if (depth >= _maxFlatDepth) {
      return [];
    }
    final results = <({String path, String label})>[];

    if (data is Map) {
      for (final entry in data.entries) {
        final key = entry.key.toString();
        if (_binaryKeys.contains(key)) continue;
        final childPath = pathPrefix.isEmpty ? key : '$pathPrefix.$key';
        final childLabel = labelPrefix.isEmpty ? key : '$labelPrefix → $key';
        final child = entry.value;

        if (child is Map || child is List) {
          // Offer the intermediate node itself (user might want the whole map).
          results.add((path: childPath, label: childLabel));
          // Then recurse.
          results.addAll(
            _flattenResult(
              child,
              pathPrefix: childPath,
              labelPrefix: childLabel,
              depth: depth + 1,
            ),
          );
        } else if (_isUsableScalar(child)) {
          results.add((path: childPath, label: childLabel));
        }
      }
    } else if (data is List) {
      final cap = data.length > 5 ? 5 : data.length;
      for (int i = 0; i < cap; i++) {
        final childPath = '$pathPrefix.$i';
        final childLabel = '$labelPrefix → [$i]';
        final child = data[i];
        if (child is Map || child is List) {
          results.add((path: childPath, label: childLabel));
          results.addAll(
            _flattenResult(
              child,
              pathPrefix: childPath,
              labelPrefix: childLabel,
              depth: depth + 1,
            ),
          );
        } else if (_isUsableScalar(child)) {
          results.add((path: childPath, label: childLabel));
        }
      }
    }
    return results;
  }

  /// True when [v] is a scalar value worth exposing as a template variable.
  static bool _isUsableScalar(dynamic v) {
    if (v == null) return false;
    if (v is bool || v is num) return true;
    if (v is String) return v.isNotEmpty;
    return false;
  }

  // ────────────────────────────────────────────────────────────────────────

  /// True when this node is a Display device-control node.
  bool get _isDisplayNode =>
      node.type == NodeTypeIds.deviceControl &&
      (node.config[NodeFieldKeys.category] as String? ?? '') ==
          NodeConfigValues.categoryDisplay;

  bool get _isTtsNode => node.type == NodeTypeIds.tts;

  bool get _ttsHasTextSource => ProgramConstants.isFilledConfigString(
    node.config[NodeFieldKeys.textInputPath],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ProgramConstants.getNodeSchema(node.type);
    final requiredFields = schema['requiredFields'] as List<String>? ?? [];
    final optionalFields = schema['optionalFields'] as List<String>? ?? [];
    var visibleRequired = _filterByCategory(requiredFields)
        .where((f) => !_uiHiddenFields.contains(f))
        .toList();
    var visibleOptional = _filterByCategory(optionalFields)
        .where((f) => !_uiHiddenFields.contains(f))
        .toList();

    // ── Display node: merge 'text' into 'textInputPath' ───────────────────
    // The executor reads textInputPath first and falls back to config['text'].
    // We show ONE unified field ('textInputPath' rendered as a template-aware
    // text area) and suppress the separate 'text' field entirely to eliminate
    // the confusing "Display Text" vs "Text Source" duplication.
    if (_isDisplayNode) {
      visibleRequired = visibleRequired
          .where((f) => f != NodeFieldKeys.text)
          .toList();
      visibleOptional = visibleOptional
          .where((f) => f != NodeFieldKeys.text)
          .toList();

      // Migrate legacy: if textInputPath is empty but text is set, copy forward.
      final hasTextInput =
          (node.config[NodeFieldKeys.textInputPath] as String? ?? '')
              .isNotEmpty;
      final legacyText = node.config[NodeFieldKeys.text] as String? ?? '';
      if (!hasTextInput && legacyText.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          onFieldChanged(NodeFieldKeys.textInputPath, legacyText);
        });
      }
    }

    final allVisible = [...visibleRequired, ...visibleOptional];

    if (allVisible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(
          'No configurable fields for this node type',
          style: SimpleProgramTheme.nodeFieldOptional(context),
        ),
      );
    }

    return Padding(
      padding: padding ?? const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final field in visibleRequired)
            _buildFieldWidget(context, field, isRequired: true),
          for (final field in visibleOptional)
            _buildFieldWidget(context, field, isRequired: false),
        ],
      ),
    );
  }

  List<String> _filterByCategory(List<String> fields) {
    if (node.type != NodeTypeIds.deviceControl) {
      return fields;
    }
    final category =
        node.config[NodeFieldKeys.category] as String? ??
        NodeConfigValues.categoryDisplay;
    final allowed =
        NodeFieldMetadata.deviceControlAllowedFields[category] ?? const {};
    return fields.where((f) => allowed.isEmpty || allowed.contains(f)).toList();
  }

  Widget _buildFieldWidget(
    BuildContext context,
    String fieldName, {
    required bool isRequired,
  }) {
    final metadata = ProgramConstants.getFieldMetadata(node.type, fieldName);
    final currentValue = node.config[fieldName];
    final fieldType = metadata['type'] as String? ?? 'dynamic';

    final isEmpty =
        currentValue == null || currentValue.toString().trim().isEmpty;
    final showValidator =
        isRequired || showOptionalValidators || (!isRequired && !isEmpty);

    // For the merged Display Text field, override the label to "Display Text"
    // since it now acts as a unified free-text + variable picker, not a slot.
    // TTS `text` would otherwise inherit the global "Display Text" label.
    final String? labelOverride;
    if (_isDisplayNode && fieldName == NodeFieldKeys.textInputPath) {
      labelOverride = 'Display Text';
    } else if (_isTtsNode && fieldName == NodeFieldKeys.text) {
      labelOverride = 'Text to speak';
    } else {
      labelOverride = null;
    }

    Widget input = _buildFieldInput(
      context,
      fieldName,
      fieldType,
      currentValue,
      metadata,
    );
    if (_isTtsNode && fieldName == NodeFieldKeys.text && _ttsHasTextSource) {
      input = IgnorePointer(child: Opacity(opacity: 0.45, child: input));
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          labelOverride != null
              ? _buildRawLabel(context, labelOverride, isRequired, fieldName)
              : _buildFieldLabel(context, fieldName, isRequired, metadata),
          const SizedBox(height: 8),
          input,
          if (_isTtsNode && fieldName == NodeFieldKeys.textInputPath) ...[
            const SizedBox(height: 4),
            Text(
              'From a previous step. Used first when set.',
              style: _hintTextStyle(context),
            ),
          ],
          if (_isTtsNode && fieldName == NodeFieldKeys.text) ...[
            const SizedBox(height: 4),
            Text(
              _ttsHasTextSource
                  ? 'Text Source is set — typed text is ignored until you clear the source.'
                  : 'Type words to speak when Text Source is empty.',
              style: _hintTextStyle(context),
            ),
          ],
          if (showValidator) ...[
            const SizedBox(height: 4),
            FieldValidator(
              nodeType: node.type,
              fieldName: fieldName,
              fieldValue: currentValue,
              showLabel: showValidationLabels,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFieldLabel(
    BuildContext context,
    String fieldName,
    bool isRequired,
    Map<String, dynamic> metadata,
  ) {
    return Row(
      children: [
        Flexible(
          child: Text(
            _humanLabel(fieldName),
            style: _labelTextStyle(context),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (isRequired) ...[
          const SizedBox(width: 4),
          Text(
            '*',
            style: SimpleProgramTheme.fieldRequiredMarker(context)
                .copyWith(fontSize: compactTypography ? 12 : null),
          ),
        ],
        if (_isAutoFilled(fieldName)) ...[
          const SizedBox(width: 6),
          _autoBadge(context),
        ],
        if (showDefaultHints &&
            metadata['default'] != null &&
            metadata['default'].toString().isNotEmpty) ...[
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.grey.shade200,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'default: ${metadata['default']}',
                style: SimpleProgramTheme.nodeFieldDefaultBadge(context),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// True when auto-wire filled [fieldName] (and it still has a value).
  bool _isAutoFilled(String fieldName) {
    final auto = node.config[GuidedEditorKeys.autoSlotsKey];
    if (auto is! List || !auto.contains(fieldName)) {
      return false;
    }
    return (node.config[fieldName]?.toString().trim() ?? '').isNotEmpty;
  }

  /// Returns a human-readable display name for a camelCase field key.
  ///
  /// Curated overrides are checked first (e.g. `textInputPath` → `Text Source`).
  /// Unknown fields are split by camelCase boundaries and title-cased.
  static String _humanLabel(String fieldName) {
    const overrides = <String, String>{
      // Slot / path fields
      'textInputPath': 'Text Source',
      'imageInputPath': 'Image Source',
      'audioInputPath': 'Audio Source',
      'audioKey': 'Audio Source',
      'inputPath': 'Input Variable',
      // Device — display
      'displayAction': 'Display Action',
      'text': 'Display Text',
      'duration': 'Duration (ms)',
      // Device — camera
      'cameraAction': 'Camera Action',
      'captureFormat': 'Capture Format',
      'quality': 'Photo Quality',
      'resolution': 'Resolution',
      // Device — microphone
      'audioAction': 'Microphone Action',
      'recordDuration':
          'Record Duration (s, max ${NodeConfigValues.maxRecordDurationSeconds})',
      'returnAudioBytes': 'Return Audio Bytes',
      'attachImage': 'Send Photo From Earlier Step',
      'attachAudio': 'Send Recording From Earlier Step',
      'useAvatar': 'Use My Avatar',
      // Device — IMU
      'imuAction': 'IMU Action',
      // Device — category
      'category': 'Device Type',
      // HTTP
      'method': 'HTTP Method',
      'url': 'URL',
      'headers': 'Headers (JSON)',
      'body': 'Request Body',
      'timeout': 'Timeout (s)',
      'timeoutMs': 'Timeout (ms)',
      'responseType': 'Response Type',
      // AI
      'prompt': 'Prompt',
      'systemPrompt': 'System Prompt',
      'model': 'Model',
      'detail': 'Image Detail',
      // TTS / STT
      'language': 'Language',
      'sourceLang': 'Source Language',
      'targetLang': 'Target Language',
      // Generic
      'saveAs': 'Save Result As',
      'query': 'Query',
      'message': 'Message',
      'name': 'Name',
      'content': 'Content',
      'description': 'Description',
      'notes': 'Notes',
      'command': 'Command',
      'token': 'API Token',
      'wakeMode': 'Wake Mode',
      'toolName': 'Tool',
      'directory': 'Save Directory',
      'format': 'File Format',
      'fileName': 'Suggested File Name',
      'fileKind': 'File Type',
    };

    if (overrides.containsKey(fieldName)) {
      return overrides[fieldName]!;
    }

    // camelCase → "Title Case Words"
    final spaced = fieldName.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (m) => ' ${m.group(0)}',
    );
    return spaced
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// Renders a pre-formatted label string (used when the label is overridden
  /// rather than derived from the field name, e.g. "Display Text").
  Widget _buildRawLabel(
    BuildContext context,
    String label,
    bool isRequired,
    String fieldName,
  ) {
    return Row(
      children: [
        Flexible(
          child: Text(
            label,
            style: _labelTextStyle(context),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (isRequired) ...[
          const SizedBox(width: 4),
          Text(
            '*',
            style: SimpleProgramTheme.fieldRequiredMarker(context)
                .copyWith(fontSize: compactTypography ? 12 : null),
          ),
        ],
        if (_isAutoFilled(fieldName)) ...[
          const SizedBox(width: 6),
          _autoBadge(context),
        ],
      ],
    );
  }

  /// "Auto" badge — same look as the "default:" hint badge.
  Widget _autoBadge(BuildContext context) {
    return Tooltip(
      message:
          'Connected automatically to an earlier step. '
          'Pick another source to change it.',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          'Auto',
          style: SimpleProgramTheme.nodeFieldDefaultBadge(context),
        ),
      ),
    );
  }

  /// Returns a lowercase, human-readable noun for use in "Enter …" hints.
  /// Uses [_humanLabel] but strips display-specific suffixes and lowercases.
  static String _fieldHint(String fieldName) {
    // For slot/path fields the label isn't useful as a hint — use the
    // raw field name directly.
    const slotFields = {
      'imageInputPath',
      'audioInputPath',
      'textInputPath',
      'inputPath',
      'audioKey',
    };
    if (slotFields.contains(fieldName)) {
      return fieldName;
    }
    final label = _humanLabel(fieldName);
    // Strip trailing units/suffixes like "(ms)", "(%)", "(JSON)", "(cron)" for
    // a cleaner hint, then lowercase.
    final clean = label.replaceAll(RegExp(r'\s*\([^)]*\)$'), '').trim();
    return clean.toLowerCase();
  }

  Widget _buildFieldInput(
    BuildContext context,
    String fieldName,
    String fieldType,
    dynamic currentValue,
    Map<String, dynamic> metadata,
  ) {
    if (programId != null) {
      final dataType = _varPathDataType(fieldName);
      if (dataType != null) {
        // For Display nodes, textInputPath is the merged "Display Text" field.
        // Render a template-aware text area so the user can type static text
        // OR insert an upstream variable — one control, no confusion.
        if (_isDisplayNode && fieldName == NodeFieldKeys.textInputPath) {
          return _buildDisplayTextField(currentValue);
        }
        return ContextSlotDropdown(
          programId: programId!,
          node: node,
          fieldName: fieldName,
          currentValue: currentValue?.toString(),
          dataType: dataType,
          compactTypography: compactTypography,
          emptyHint: _isTtsNode ? GuidedUiStrings.ttsNoUpstreamTypeBelow : null,
          onChanged: (tpl) => onFieldChanged(fieldName, tpl),
          onClear: () => onFieldChanged(fieldName, ''),
        );
      }
    }

    // ── Special field overrides ───────────────────────────────────────────────
    // HTTP API / n8n: headers → full Public/Private headers editor
    if (fieldName == 'headers' &&
        (node.type == NodeTypeIds.httpApi || node.type == NodeTypeIds.n8n) &&
        programId != null) {
      return HttpApiHeadersEditor(node: node, programId: programId!);
    }
    // Check for enum constraints first
    final constraints = metadata['constraints'] as List? ?? [];
    final enumConstraint = constraints.firstWhere(
      (c) => c['type'] == 'enum',
      orElse: () => null,
    );

    if (enumConstraint != null) {
      return _buildEnumDropdown(
        context,
        fieldName,
        currentValue,
        enumConstraint['values'] as List,
      );
    }

    // Handle different field types
    switch (fieldType.toLowerCase()) {
      case 'string':
        final urlConstraint = constraints.any((c) => c['type'] == 'url');
        if (urlConstraint) {
          return _buildUrlField(context, fieldName, currentValue);
        }

        final lengthConstraint = constraints.firstWhere(
          (c) => c['type'] == 'length',
          orElse: () => null,
        );

        if (_isMultilineField(fieldName)) {
          return _buildMultilineTextField(
            context,
            fieldName,
            currentValue,
            lengthConstraint,
          );
        }

        return _buildTextField(
          context,
          fieldName,
          currentValue,
          lengthConstraint,
        );

      case 'int':
      case 'double':
      case 'num':
        final rangeConstraint = constraints.firstWhere(
          (c) => c['type'] == 'range',
          orElse: () => null,
        );
        return _buildNumberField(
          context,
          fieldName,
          currentValue,
          fieldType,
          rangeConstraint,
        );

      case 'bool':
        return _buildBooleanField(fieldName, currentValue);

      case 'map':
        return _buildMapField(context, fieldName, currentValue);

      case 'list':
        return _buildListField(context, fieldName, currentValue);

      default:
        return _buildTextField(context, fieldName, currentValue, null);
    }
  }

  ContextVarDataType? _varPathDataType(String name) {
    return switch (name) {
      'textInputPath' => ContextVarDataType.text,
      'imageInputPath' => ContextVarDataType.image,
      'audioInputPath' => ContextVarDataType.audio,
      'audioKey' => ContextVarDataType.audio,
      // inputPath accepts any type, but binary blobs are filtered inside
      // _buildSlotOptions via _keyMatchesType to keep the list sensible.
      'inputPath' => ContextVarDataType.any,
      _ => null,
    };
  }

  /// Unified "Display Text" field for Display nodes.
  ///
  /// Renders a [_TemplateAwareTextField] that writes to `textInputPath` so
  /// users can type static text, mix static + template tokens, or pick a
  /// whole upstream variable with the ⚡ picker — all in one control instead
  /// of the old split between a free "Display Text" area and a "Text Source"
  /// slot dropdown.
  Widget _buildDisplayTextField(dynamic currentValue) {
    return _TemplateAwareTextField(
      fieldName: NodeFieldKeys.textInputPath,
      initialValue: currentValue?.toString() ?? '',
      programId: programId!,
      node: node,
      autoSave: autoSave,
      compactTypography: compactTypography,
      onRawChanged: (raw) => onFieldChanged(NodeFieldKeys.textInputPath, raw),
      hintOverride: compactTypography
          ? 'Type text or tap ⚡ to insert a variable.'
          : 'Type static text, or tap ⚡ to pick a variable.\n'
                'Tip: run the program once to auto-discover fields from HTTP API / n8n steps.',
    );
  }

  Widget? _suffixValidator(String fieldName, dynamic currentValue) {
    if (!showInlineSuffixValidators) {
      return null;
    }
    return FieldValidator(
      nodeType: node.type,
      fieldName: fieldName,
      fieldValue: currentValue,
    );
  }

  Widget _buildTextField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
    Map<String, dynamic>? lengthConstraint,
  ) {
    final controller = TextEditingController(
      text: currentValue?.toString() ?? '',
    );
    final inputConfig = _inferStringInputType(fieldName);

    return TextField(
      controller: controller,
      style: _inputTextStyle(context),
      decoration: _fieldDecoration(
        context,
        hintText: 'Enter ${NodeFieldBuilder._fieldHint(fieldName)}…',
        suffixIcon: _suffixValidator(fieldName, currentValue),
      ),
      keyboardType: inputConfig.$1,
      inputFormatters: inputConfig.$2,
      onChanged: autoSave ? (value) => onFieldChanged(fieldName, value) : null,
      onSubmitted: (value) => onFieldChanged(fieldName, value),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      maxLength: lengthConstraint?['max'],
    );
  }

  bool _isMultilineField(String fieldName) {
    return NodeFieldMetadata.multilineFields.contains(fieldName);
  }

  Widget _buildMultilineTextField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
    Map<String, dynamic>? lengthConstraint,
  ) {
    // Speak Text's typed field is literal only — variables belong in Text Source.
    if (programId != null && !(_isTtsNode && fieldName == NodeFieldKeys.text)) {
      return _TemplateAwareTextField(
        fieldName: fieldName,
        initialValue: currentValue?.toString() ?? '',
        programId: programId!,
        node: node,
        autoSave: autoSave,
        compactTypography: compactTypography,
        onRawChanged: (raw) => onFieldChanged(fieldName, raw),
        maxLength: lengthConstraint?['max'],
      );
    }

    // Fallback for contexts without a program (e.g. standalone editor).
    final controller = TextEditingController(
      text: currentValue?.toString() ?? '',
    );
    return TextField(
      controller: controller,
      style: _inputTextStyle(context),
      minLines: 3,
      maxLines: 12,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      decoration: InputDecoration(
        border: const OutlineInputBorder(),
        hintText: 'Enter ${NodeFieldBuilder._fieldHint(fieldName)}\u2026',
        hintStyle: _hintTextStyle(context),
        alignLabelWithHint: true,
      ),
      onChanged: autoSave ? (value) => onFieldChanged(fieldName, value) : null,
      onSubmitted: (value) => onFieldChanged(fieldName, value),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
      maxLength: lengthConstraint?['max'],
    );
  }

  Widget _buildUrlField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
  ) {
    final controller = TextEditingController(
      text: currentValue?.toString() ?? '',
    );

    return TextField(
      controller: controller,
      style: _inputTextStyle(context),
      decoration: _fieldDecoration(
        context,
        hintText: 'https://example.com',
        suffixIcon: _suffixValidator(fieldName, currentValue),
      ).copyWith(prefixIcon: const Icon(Icons.link, size: 18)),
      keyboardType: TextInputType.url,
      autocorrect: false,
      onChanged: autoSave ? (value) => onFieldChanged(fieldName, value) : null,
      onSubmitted: (value) => onFieldChanged(fieldName, value),
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }

  /// Infers [TextInputType] and [TextInputFormatter]s for a String-typed field
  /// based on its name. This covers fields declared as `String` in the schema
  /// that are semantically numeric (e.g. `duration`, `quality`, `checkIntervalMs`).
  ///
  /// Uses an EXPLICIT whitelist — broad suffix/contains patterns are intentionally
  /// avoided because they incorrectly match fields like `saveAs` (ends with 's'),
  /// `headers`, `bytes`, `status`, etc.
  ///
  /// Returns a tuple: `(keyboardType, inputFormatters)`.
  (TextInputType, List<TextInputFormatter>) _inferStringInputType(
    String fieldName,
  ) {
    // ── Explicit integer fields (digits only, no decimal) ──────────────────
    // These are String-typed in the schema but semantically hold integer values.
    if (NodeFieldMetadata.integerFields.contains(fieldName)) {
      return (TextInputType.number, [FilteringTextInputFormatter.digitsOnly]);
    }

    // ── Explicit decimal fields (digits + dot) ─────────────────────────────
    if (NodeFieldMetadata.decimalFields.contains(fieldName)) {
      return (
        const TextInputType.numberWithOptions(decimal: true),
        [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      );
    }

    // ── Explicit email fields ──────────────────────────────────────────────
    if (NodeFieldMetadata.emailFields.contains(fieldName)) {
      return (TextInputType.emailAddress, []);
    }

    // All other String fields (saveAs, prompt, text, query, targetLang,
    // headers, body, name, template, etc.) → regular text keyboard.
    return (TextInputType.text, []);
  }

  Widget _buildNumberField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
    String fieldType,
    Map<String, dynamic>? rangeConstraint,
  ) {
    final controller = TextEditingController(
      text: currentValue?.toString() ?? '',
    );

    return TextField(
      controller: controller,
      style: _inputTextStyle(context),
      decoration: _fieldDecoration(
        context,
        hintText: 'Enter number',
        suffixIcon: _suffixValidator(fieldName, currentValue),
      ),
      keyboardType: fieldType == 'int'
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        if (fieldType == 'int') FilteringTextInputFormatter.digitsOnly,
        if (fieldType != 'int')
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.-]')),
      ],
      onChanged: autoSave
          ? (value) {
              final parsed = fieldType == 'int'
                  ? int.tryParse(value)
                  : double.tryParse(value);
              onFieldChanged(fieldName, parsed);
            }
          : null,
      onSubmitted: (value) {
        final parsed = fieldType == 'int'
            ? int.tryParse(value)
            : double.tryParse(value);
        onFieldChanged(fieldName, parsed);
      },
      onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }

  /// Switches whose executor treats "unset" as on — show them as on.
  static const _unsetMeansOn = {NodeFieldKeys.returnAudioBytes};

  Widget _buildBooleanField(String fieldName, dynamic currentValue) {
    final value = currentValue is bool
        ? currentValue
        : _unsetMeansOn.contains(fieldName);

    // The field label above already names it; the switch says on / off.
    return SwitchListTile(
      title: Text(value ? 'On' : 'Off'),
      value: value,
      onChanged: (newValue) => onFieldChanged(fieldName, newValue),
      contentPadding: EdgeInsets.zero,
      secondary:
          _suffixValidator(fieldName, currentValue) ?? const SizedBox.shrink(),
    );
  }

  Widget _buildEnumDropdown(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
    List values,
  ) {
    final stringValues = values.map((v) => v.toString()).toList();
    final selectedValue = currentValue?.toString();
    final inputStyle = _inputTextStyle(context);
    // Photo quality left unset captures at Medium — show that, not a blank.
    final fallbackValue =
        fieldName == NodeFieldKeys.quality &&
            stringValues.contains(DevicePhotoDefaults.qualityMedium)
        ? DevicePhotoDefaults.qualityMedium
        : null;
    final effectiveValue =
        selectedValue != null && stringValues.contains(selectedValue)
        ? selectedValue
        : fallbackValue;

    return Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme.copyWith(
          bodyLarge: inputStyle,
          bodyMedium: inputStyle,
          titleMedium: inputStyle,
        ),
      ),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$fieldName-${effectiveValue ?? 'none'}'),
        isExpanded: true,
        initialValue: effectiveValue,
        style: inputStyle,
        icon: Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 20,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
        decoration: _fieldDecoration(
          context,
          hintText: 'Select ${_humanLabel(fieldName)}',
          suffixIcon: _suffixValidator(fieldName, currentValue),
        ),
        items: stringValues.map((value) {
          return DropdownMenuItem<String>(
            value: value,
            child: Text(
              _enumOptionLabel(fieldName, value),
              overflow: TextOverflow.ellipsis,
              style: inputStyle,
            ),
          );
        }).toList(),
        selectedItemBuilder: (context) {
          return stringValues.map((value) {
            return Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _enumOptionLabel(fieldName, value),
                overflow: TextOverflow.ellipsis,
                style: inputStyle,
              ),
            );
          }).toList();
        },
        onChanged: (value) => onFieldChanged(fieldName, value),
      ),
    );
  }

  Widget _buildMapField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
  ) {
    String jsonText = '';
    try {
      jsonText = currentValue != null
          ? const JsonEncoder.withIndent('  ').convert(currentValue)
          : '{}';
    } catch (e) {
      jsonText = currentValue?.toString() ?? '{}';
    }

    final controller = TextEditingController(text: jsonText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            hintText: '{"key": "value"}',
            suffixIcon: _suffixValidator(fieldName, currentValue),
          ),
          maxLines: 4,
          style: SimpleProgramTheme.monospaceField(context),
          onChanged: autoSave
              ? (value) => _handleJsonInput(fieldName, value)
              : null,
          onSubmitted: (value) => _handleJsonInput(fieldName, value),
        ),
        const SizedBox(height: 4),
        Text(
          'Enter valid JSON object',
          style: SimpleProgramTheme.fieldHintSmall(context)
              .copyWith(fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildListField(
    BuildContext context,
    String fieldName,
    dynamic currentValue,
  ) {
    String jsonText = '';
    try {
      jsonText = currentValue != null
          ? const JsonEncoder.withIndent('  ').convert(currentValue)
          : '[]';
    } catch (e) {
      jsonText = currentValue?.toString() ?? '[]';
    }

    final controller = TextEditingController(text: jsonText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controller,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            hintText: '["item1", "item2"]',
            suffixIcon: _suffixValidator(fieldName, currentValue),
          ),
          maxLines: 4,
          style: SimpleProgramTheme.monospaceField(context),
          onChanged: autoSave
              ? (value) => _handleJsonInput(fieldName, value)
              : null,
          onSubmitted: (value) => _handleJsonInput(fieldName, value),
        ),
        const SizedBox(height: 4),
        Text(
          'Enter valid JSON array',
          style: SimpleProgramTheme.fieldHintSmall(context)
              .copyWith(fontSize: 12),
        ),
      ],
    );
  }

  void _handleJsonInput(String fieldName, String value) {
    try {
      final parsed = jsonDecode(value);
      onFieldChanged(fieldName, parsed);
    } catch (e) {
      // Keep the string value if JSON parsing fails
      // The validator will show an error
      onFieldChanged(fieldName, value);
    }
  }
}

/// Compact field builder for inline editing
class CompactNodeFieldBuilder extends ConsumerWidget {
  final SimpleNode node;
  final FieldChangeCallback onFieldChanged;
  final List<String>? fieldsToShow;

  const CompactNodeFieldBuilder({
    super.key,
    required this.node,
    required this.onFieldChanged,
    this.fieldsToShow,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ProgramConstants.getNodeSchema(node.type);
    final requiredFields = schema['requiredFields'] as List<String>? ?? [];

    final fields = fieldsToShow ?? requiredFields.take(2).toList();

    if (fields.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: fields
          .map((field) => _buildCompactField(context, field))
          .toList(),
    );
  }

  Widget _buildCompactField(BuildContext context, String fieldName) {
    final metadata = ProgramConstants.getFieldMetadata(node.type, fieldName);
    final currentValue = node.config[fieldName];
    final constraints = metadata['constraints'] as List? ?? [];
    final enumConstraint = constraints.firstWhere(
      (c) => c['type'] == 'enum',
      orElse: () => null,
    );

    if (enumConstraint != null) {
      return SizedBox(
        width: 120,
        child: DropdownButtonFormField<String>(
          initialValue:
              enumConstraint['values'].contains(currentValue?.toString())
              ? currentValue?.toString()
              : null,
          decoration: InputDecoration(
            labelText: fieldName,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          items: (enumConstraint['values'] as List).map((value) {
            return DropdownMenuItem<String>(
              value: value.toString(),
              child: Text(value.toString(), overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (value) => onFieldChanged(fieldName, value),
        ),
      );
    }

    return SizedBox(
      width: 120,
      child: TextField(
        controller: TextEditingController(text: currentValue?.toString() ?? ''),
        decoration: InputDecoration(
          labelText: fieldName,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onSubmitted: (value) => onFieldChanged(fieldName, value),
      ),
    );
  }
}

// ─── _TemplateAwareTextField ────────────────────────────────────────────────
//
// A multiline text field that:
//   • Stores raw {{key}} template syntax internally (for the executor).
//   • Displays human-readable labels ("Ask Noa") in the field.
//   • Deletes tokens atomically: one backspace removes the whole label.
//   • Shows a compact "Insert variable" dropdown below.
// ────────────────────────────────────────────────────────────────────────────

class _TemplateAwareTextField extends ConsumerStatefulWidget {
  final String fieldName;
  final String initialValue;
  final String programId;
  final SimpleNode node;
  final bool autoSave;
  final void Function(String raw) onRawChanged;
  final int? maxLength;

  /// Optional override for the placeholder text shown when the field is empty.
  final String? hintOverride;
  final bool compactTypography;

  const _TemplateAwareTextField({
    required this.fieldName,
    required this.initialValue,
    required this.programId,
    required this.node,
    required this.autoSave,
    required this.onRawChanged,
    this.maxLength,
    this.hintOverride,
    this.compactTypography = false,
  });

  @override
  ConsumerState<_TemplateAwareTextField> createState() =>
      _TemplateAwareTextFieldState();
}

class _TemplateAwareTextFieldState
    extends ConsumerState<_TemplateAwareTextField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  /// Raw value with {{key}} placeholders — what gets saved to node.config.
  late String _rawValue;

  /// Display text that was in the controller on the previous frame.
  /// Used to detect partial label deletion from a software keyboard.
  String _prevDisplay = '';

  // ── label maps ─────────────────────────────────────────────────────────────
  // Rebuilt from the graph every build() pass.
  // label ("Ask Noa") → token ("{{noa_result}}")
  final Map<String, String> _labelToToken = {};
  // token ("{{noa_result}}") → label ("Ask Noa")
  final Map<String, String> _tokenToLabel = {};

  @override
  void initState() {
    super.initState();
    _rawValue = widget.initialValue;
    _focus = FocusNode(onKeyEvent: _handleKeyEvent);
    _ctrl = TextEditingController();
    // Text will be set once maps are built in the first build().
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ── label map construction ─────────────────────────────────────────────────

  void _rebuildMaps(SimpleGraph graph) {
    _labelToToken.clear();
    _tokenToLabel.clear();

    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(widget.node.id);
    if (myIndex <= 0) {
      return;
    }

    // Read the live results so we can expand nested JSON keys dynamically.
    final executionResults = ref.read(simpleExecutionResultsProvider);

    for (int i = myIndex - 1; i >= 0; i--) {
      final candidate = graph.byId[order[i]];
      if (candidate == null) {
        continue;
      }
      final saveAs = candidate.config['saveAs']?.toString();
      if (saveAs == null || saveAs.isEmpty) {
        continue;
      }
      // Skip raw binary outputs.
      if (NodeFieldBuilder._binaryKeys.contains(saveAs)) {
        continue;
      }
      final nodeLabel = candidate.label.isNotEmpty ? candidate.label : saveAs;

      // ── Dynamic expansion from live result ────────────────────────────
      final liveResult = executionResults[candidate.id];
      if (liveResult != null && (liveResult is Map || liveResult is List)) {
        final paths = NodeFieldBuilder._flattenResult(liveResult);
        for (final entry in paths) {
          final displayLabel = '$nodeLabel → ${entry.label}';
          final token = '{{$saveAs.${entry.path}}}';
          _labelToToken[displayLabel] = token;
          _tokenToLabel[token] = displayLabel;
        }
        // Always register the top-level whole-result token too.
        final wholeLabel = '$nodeLabel (full result)';
        final wholeToken = '{{$saveAs}}';
        _labelToToken[wholeLabel] = wholeToken;
        _tokenToLabel[wholeToken] = wholeLabel;
        continue;
      }

      // ── Static fallback (no run yet) ───────────────────────────────────
      final staticKeys = NodeFieldBuilder._staticSubKeys[candidate.type];
      if (staticKeys != null && staticKeys.isNotEmpty) {
        for (final entry in staticKeys) {
          final displayLabel = '$nodeLabel → ${entry.label}';
          final token = '{{$saveAs.${entry.path}}}';
          _labelToToken[displayLabel] = token;
          _tokenToLabel[token] = displayLabel;
        }
        final wholeLabel = '$nodeLabel (full result)';
        final wholeToken = '{{$saveAs}}';
        _labelToToken[wholeLabel] = wholeToken;
        _tokenToLabel[wholeToken] = wholeLabel;
      } else {
        // Simple node — single top-level output.
        final token = '{{$saveAs}}';
        _labelToToken[nodeLabel] = token;
        _tokenToLabel[token] = nodeLabel;
      }
    }
  }

  // ── raw ↔ display conversion ───────────────────────────────────────────────

  String _rawToDisplay(String raw) {
    var result = raw;
    _tokenToLabel.forEach((token, label) {
      result = result.replaceAll(token, label);
    });
    return result;
  }

  String _displayToRaw(String display) {
    var result = display;
    _labelToToken.forEach((label, token) {
      result = result.replaceAll(label, token);
    });
    return result;
  }

  // ── backspace interception ─────────────────────────────────────────────────

  /// Physical keyboard: intercept backspace before the character is removed.
  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.backspace) {
      return KeyEventResult.ignored;
    }
    if (!_ctrl.selection.isCollapsed) {
      return KeyEventResult.ignored; // let default handle selection delete
    }

    final cursor = _ctrl.selection.baseOffset;
    if (cursor <= 0) {
      return KeyEventResult.ignored;
    }

    final before = _ctrl.text.substring(0, cursor);
    for (final label in _labelToToken.keys) {
      if (before.endsWith(label)) {
        _deleteLabel(label, cursor);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  /// Software keyboard (mobile): detect when onChanged fires with a partial
  /// label at the end of the text and remove the entire label.
  void _onChanged(String newDisplay) {
    if (newDisplay.length < _prevDisplay.length) {
      // Something was deleted — check for a partial label at end.
      for (final label in _labelToToken.keys) {
        for (int len = label.length - 1; len >= 1; len--) {
          final partial = label.substring(0, len);
          if (newDisplay.endsWith(partial)) {
            // Partial deletion of a label — remove the remnant entirely.
            final clean = newDisplay.substring(0, newDisplay.length - len);
            _prevDisplay = clean;
            _rawValue = _displayToRaw(clean);
            _ctrl.value = TextEditingValue(
              text: clean,
              selection: TextSelection.collapsed(offset: clean.length),
            );
            widget.onRawChanged(_rawValue);
            return;
          }
        }
      }
    }

    _prevDisplay = newDisplay;
    _rawValue = _displayToRaw(newDisplay);
    if (widget.autoSave) {
      widget.onRawChanged(_rawValue);
    }
  }

  void _deleteLabel(String label, int cursor) {
    final text = _ctrl.text;
    final newText =
        text.substring(0, cursor - label.length) + text.substring(cursor);
    final newOffset = cursor - label.length;
    _prevDisplay = newText;
    _rawValue = _displayToRaw(newText);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    widget.onRawChanged(_rawValue);
  }

  // ── token insertion ────────────────────────────────────────────────────────

  void _insertToken(String token, String label) {
    // Register mapping immediately so it round-trips correctly.
    _labelToToken[label] = token;
    _tokenToLabel[token] = label;

    final text = _ctrl.text;
    final offset = _ctrl.selection.baseOffset;
    final pos = offset < 0 ? text.length : offset;
    final before = text.substring(0, pos);
    final after = text.substring(pos);
    final sepBefore = before.isNotEmpty && !before.endsWith(' ') ? ' ' : '';
    final newDisplay = '$before$sepBefore$label $after';
    final newOffset = pos + sepBefore.length + label.length + 1;

    _prevDisplay = newDisplay;
    _rawValue = _displayToRaw(newDisplay);

    _ctrl.value = TextEditingValue(
      text: newDisplay,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    widget.onRawChanged(_rawValue);
  }

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final graph = ref.watch(simpleGraphProvider(widget.programId));

    // Rebuild label ↔ token maps from current graph.
    _rebuildMaps(graph);

    // Sync controller display when not focused (e.g. after external update).
    if (!_focus.hasFocus) {
      final expected = _rawToDisplay(_rawValue);
      if (_ctrl.text != expected) {
        _ctrl.text = expected;
        _prevDisplay = expected;
      }
    }

    // Build upstream text-output options for the dropdown.
    // Dynamic: live execution results are flattened into per-leaf-path options.
    // Fallback: static sub-key hints from _staticSubKeys when no run exists yet.
    final executionResults = ref.watch(simpleExecutionResultsProvider);
    final options = <({String label, String token, IconData icon})>[];
    final order = graph.topologicalOrder;
    final myIndex = order.indexOf(widget.node.id);
    if (myIndex > 0) {
      for (int i = myIndex - 1; i >= 0; i--) {
        final candidate = graph.byId[order[i]];
        if (candidate == null) {
          continue;
        }
        final saveAs = candidate.config['saveAs']?.toString();
        // Fall back to the registry's primary output key when saveAs isn't
        // explicitly set (first instance of a node type uses the default key).
        final effectiveSaveAs = (saveAs != null && saveAs.isNotEmpty)
            ? saveAs
            : (() {
                final info = NodeDisplayRegistry.getNodeInfo(candidate.type);
                return info?.primaryOutputKey.isNotEmpty == true
                    ? info!.primaryOutputKey
                    : info?.outputKeys.firstOrNull;
              }());
        if (effectiveSaveAs == null || effectiveSaveAs.isEmpty) {
          continue;
        }
        if (NodeFieldBuilder._binaryKeys.contains(effectiveSaveAs)) {
          continue;
        }
        final nodeLabel = candidate.label.isNotEmpty
            ? candidate.label
            : effectiveSaveAs;
        final info = NodeDisplayRegistry.getNodeInfo(candidate.type);
        final icon = info?.icon ?? Icons.data_object_rounded;

        // ── Dynamic expansion from live result ─────────────────────────
        final liveResult = executionResults[candidate.id];
        if (liveResult != null && (liveResult is Map || liveResult is List)) {
          final paths = NodeFieldBuilder._flattenResult(liveResult);
          for (final entry in paths) {
            options.add((
              label: '$nodeLabel → ${entry.label}',
              token: '{{$effectiveSaveAs.${entry.path}}}',
              icon: icon,
            ));
          }
          // Whole-result entry at the bottom of the group.
          options.add((
            label: '$nodeLabel (full result)',
            token: '{{$effectiveSaveAs}}',
            icon: Icons.data_object_rounded,
          ));
          continue;
        }

        // ── Static fallback ──────────────────────────────────────────
        final staticKeys = NodeFieldBuilder._staticSubKeys[candidate.type];
        if (staticKeys != null && staticKeys.isNotEmpty) {
          for (final entry in staticKeys) {
            options.add((
              label: '$nodeLabel → ${entry.label}',
              token: '{{$effectiveSaveAs.${entry.path}}}',
              icon: icon,
            ));
          }
          options.add((
            label: '$nodeLabel (full result)',
            token: '{{$effectiveSaveAs}}',
            icon: Icons.data_object_rounded,
          ));
        } else {
          // Simple single-output node.
          options.add((
            label: '$nodeLabel → $effectiveSaveAs',
            token: '{{$effectiveSaveAs}}',
            icon: icon,
          ));
        }
      }
    }

    // Detect upstream complex-JSON nodes that have no live result yet.
    // Used to show a targeted "tap ▶ Run" hint instead of the generic empty state.
    const complexJsonTypes = {
      NodeTypeIds.httpApi,
      NodeTypeIds.n8n,
      NodeTypeIds.openclaw,
    };
    final pendingNodes = <String>[];
    if (myIndex > 0) {
      for (int i = myIndex - 1; i >= 0; i--) {
        final candidate = graph.byId[order[i]];
        if (candidate == null) {
          continue;
        }
        if (complexJsonTypes.contains(candidate.type) &&
            executionResults[candidate.id] == null) {
          pendingNodes.add(
            candidate.label.isNotEmpty ? candidate.label : candidate.type,
          );
        }
      }
    }

    const accentColor = ProgramTheme.editorAccentLight;
    final disabledColor = Colors.black.withValues(alpha: 0.25);

    final showUpstreamPrompt = shouldShowUpstreamRunPrompt(
      programId: widget.programId,
      node: widget.node,
      ref: ref,
      dataType: ContextVarDataType.text,
      currentValue: _rawValue.isEmpty ? null : _rawValue,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GuidedUpstreamRunPrompt(
          programId: widget.programId,
          node: widget.node,
          dataType: ContextVarDataType.text,
          currentValue: _rawValue.isEmpty ? null : _rawValue,
          compact: widget.compactTypography,
        ),
        TextField(
          controller: _ctrl,
          focusNode: _focus,
          minLines: 3,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          style: widget.compactTypography
              ? AppTextStyles.input(
                  context,
                  fontSize: 13,
                ).copyWith(fontWeight: FontWeight.w400, height: 1.35)
              : null,
          decoration: InputDecoration(
            border: const OutlineInputBorder(),
            hintText:
                widget.hintOverride ??
                'Enter ${NodeFieldBuilder._fieldHint(widget.fieldName)}\u2026',
            hintStyle: widget.compactTypography
                ? AppTextStyles.hint(context, fontSize: 12)
                : null,
            alignLabelWithHint: true,
            contentPadding: widget.compactTypography
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
                : null,
          ),
          onChanged: _onChanged,
          onSubmitted: widget.autoSave
              ? null
              : (v) => widget.onRawChanged(_rawValue),
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          maxLength: widget.maxLength,
        ),
        const SizedBox(height: 6),

        // ── Variable-insert dropdown ─────────────────────────────────────
        if (options.isEmpty)
          InputDecorator(
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 14,
              ),
              prefixIcon: Icon(
                Icons.bolt_rounded,
                size: 16,
                color: disabledColor,
              ),
            ),
            child: Text(
              showUpstreamPrompt
                  ? 'Run the step above, then pick a field here'
                  : pendingNodes.isNotEmpty
                  ? 'Tap ▶ Run to see output fields from: ${pendingNodes.join(', ')}'
                  : 'No variables yet — add an upstream node first',
              style: SimpleProgramTheme.nodeFieldDisabled(
                context,
                color: disabledColor,
              ),
            ),
          )
        else
          _InsertVarDropdown(
            options: options,
            accentColor: accentColor,
            onPicked: (token, label) => _insertToken(token, label),
          ),
      ],
    );
  }
}

// Stateful dropdown that resets to hint after each pick.
class _InsertVarDropdown extends StatefulWidget {
  final List<({String label, String token, IconData icon})> options;
  final Color accentColor;
  final void Function(String token, String label) onPicked;

  const _InsertVarDropdown({
    required this.options,
    required this.accentColor,
    required this.onPicked,
  });

  @override
  State<_InsertVarDropdown> createState() => _InsertVarDropdownState();
}

class _InsertVarDropdownState extends State<_InsertVarDropdown> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: _selected,
      isExpanded: true,
      menuMaxHeight: 300,
      decoration: InputDecoration(
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        prefixIcon: Icon(
          Icons.bolt_rounded,
          size: 16,
          color: widget.accentColor,
        ),
      ),
      hint: Text(
        'Insert variable from upstream\u2026',
        style: SimpleProgramTheme.nodeFieldMuted(context),
        overflow: TextOverflow.ellipsis,
      ),
      // Always show the hint text in the closed state — this is a pure
      // "tap to insert" picker, not a selection control. The picked value
      // goes into the prompt field, NOT into this dropdown.
      selectedItemBuilder: (_) => widget.options
          .map(
            (_) => Text(
              'Insert variable from upstream\u2026',
              style: SimpleProgramTheme.nodeFieldMuted(context),
              overflow: TextOverflow.ellipsis,
            ),
          )
          .toList(),
      items: [
        for (final opt in widget.options)
          DropdownMenuItem<String>(
            value: opt.token,
            child: Row(
              children: [
                Icon(opt.icon, size: 15, color: widget.accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    opt.label,
                    style: SimpleProgramTheme.nodeFieldSectionBody(context),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: widget.accentColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    opt.token,
                    style: SimpleProgramTheme.varTokenBadge(
                      context,
                      accentColor: widget.accentColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
      onChanged: (value) {
        if (value == null) {
          return;
        }
        final opt = widget.options.firstWhere((o) => o.token == value);
        // Build a readable chip label:
        //   dot-notation token  → "NodeName.subKey"   e.g. "HTTP API.body"
        //   simple token        → "NodeName"           e.g. "Noa AI"
        final nodeName = opt.label.split(' → ').first;
        final hasDot = opt.token.contains('.');
        final chipLabel = hasDot
            ? '$nodeName.${opt.token.replaceAll(RegExp(r'^\{\{[^.]+\.'), '').replaceAll('}}', '')}'
            : nodeName;
        widget.onPicked(opt.token, chipLabel);
        // Immediately reset to hint — purely a "tap to insert" control.
        setState(() => _selected = null);
      },
    );
  }
}
