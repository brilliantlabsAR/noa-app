import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/utils/app_icons.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/features/programs/ui/widgets/pixel_dropdown.dart';

import '../simple_graph.dart';
import 'context_var_picker_button.dart';
import 'node_validator.dart';

import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// Callback type for field value changes with debouncing support
typedef InlineFieldChangeCallback = void Function(
  String fieldName,
  dynamic value,
);

/// Generic inline field editor that supports all field types used in the node system
class InlineEditableField extends ConsumerStatefulWidget {
  final SimpleNode node;
  final String fieldName;
  final InlineFieldChangeCallback onFieldChanged;
  final bool autoSave;
  final Duration debounceDuration;
  final bool showValidation;
  final EdgeInsets? padding;
  final double? width;
  final int? maxLines;

  /// When provided, a ⚡ context-variable picker button is shown in text inputs.
  final String? programId;

  const InlineEditableField({
    super.key,
    required this.node,
    required this.fieldName,
    required this.onFieldChanged,
    this.autoSave = true,
    this.debounceDuration = const Duration(milliseconds: 500),
    this.showValidation = true,
    this.padding,
    this.width,
    this.maxLines,
    this.programId,
  });

  @override
  ConsumerState<InlineEditableField> createState() =>
      _InlineEditableFieldState();
}

class _InlineEditableFieldState extends ConsumerState<InlineEditableField> {
  bool _isEditing = false;
  late TextEditingController _controller;
  Timer? _debounceTimer;
  FocusNode? _focusNode;

  dynamic get _currentValue => widget.node.config[widget.fieldName];

  Map<String, dynamic> get _metadata =>
      ProgramConstants.getFieldMetadata(widget.node.type, widget.fieldName);

  String get _fieldType => _metadata['type'] as String? ?? 'dynamic';

  List get _constraints => _metadata['constraints'] as List? ?? [];

  @override
  void initState() {
    super.initState();
    _initializeController();
  }

  @override
  void didUpdateWidget(InlineEditableField oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Update controller if field changed
    if (oldWidget.fieldName != widget.fieldName ||
        oldWidget.node.id != widget.node.id) {
      _disposeController();
      _initializeController();
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  void _initializeController() {
    _controller = TextEditingController(text: _getDisplayValue());
    _focusNode = FocusNode();

    _focusNode?.addListener(() {
      if (!_focusNode!.hasFocus && _isEditing) {
        _stopEditing();
      }
    });
  }

  void _disposeController() {
    _debounceTimer?.cancel();
    _controller.dispose();
    _focusNode?.dispose();
    _debounceTimer = null;
    _focusNode = null;
  }

  String _getDisplayValue() {
    if (_currentValue == null) {
      return '';
    }

    // Handle JSON objects and arrays with pretty printing
    if (_fieldType == 'map' || _fieldType == 'list') {
      try {
        return const JsonEncoder.withIndent('  ').convert(_currentValue);
      } catch (e) {
        return _currentValue.toString();
      }
    }

    return _currentValue.toString();
  }

  String _getDisplayLabel() {
    if (_currentValue == null || _currentValue.toString().isEmpty) {
      return 'Add ${widget.fieldName}...';
    }

    // Truncate long values for display
    final displayValue = _getDisplayValue();
    if (displayValue.length > 50) {
      return '${displayValue.substring(0, 47)}...';
    }

    return displayValue;
  }

  void _startEditing() {
    if (!mounted) {
      return;
    }

    setState(() {
      _isEditing = true;
      _controller.text = _getDisplayValue();
    });

    // Trigger haptic feedback
    HapticFeedback.lightImpact();

    // Focus the field after a short delay to ensure it's rendered
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode?.requestFocus();
    });
  }

  void _stopEditing({bool saveChanges = true}) {
    if (!mounted) {
      return;
    }

    setState(() {
      _isEditing = false;
    });

    if (saveChanges) {
      _handleValueChange(_controller.text, immediate: true);
    }

    _focusNode?.unfocus();
  }

  void _handleValueChange(String value, {bool immediate = false}) {
    _debounceTimer?.cancel();

    void processValue() {
      final dynamic parsedValue = _parseValue(value);
      widget.onFieldChanged(widget.fieldName, parsedValue);
    }

    if (immediate || !widget.autoSave) {
      processValue();
    } else {
      _debounceTimer = Timer(widget.debounceDuration, processValue);
    }
  }

  dynamic _parseValue(String value) {
    if (value.isEmpty) {
      return null;
    }

    switch (_fieldType.toLowerCase()) {
      case 'int':
        return int.tryParse(value);
      case 'double':
      case 'num':
        return double.tryParse(value);
      case 'bool':
        return value.toLowerCase() == 'true';
      case 'map':
        try {
          final parsed = jsonDecode(value);
          return parsed is Map ? parsed : null;
        } catch (e) {
          return value; // Return string if JSON parsing fails
        }
      case 'list':
        try {
          final parsed = jsonDecode(value);
          return parsed is List ? parsed : null;
        } catch (e) {
          return value; // Return string if JSON parsing fails
        }
      default:
        return value;
    }
  }

  Widget _buildDisplayMode() {
    final metadata = _metadata;
    final isRequired = metadata['required'] ?? false;

    return LayoutBuilder(
      builder: (context, constraints) {
        final labelBackgroundColor = Colors.white.withValues(alpha: 0.95);
        final borderColor = Colors.grey.withValues(alpha: 0.4);

        final container = Container(
          width: widget.width ?? constraints.maxWidth,
          margin: const EdgeInsets.only(top: 12),
          padding:
              widget.padding ??
              const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  _getDisplayLabel(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SimpleProgramTheme.fieldDisplayValue(
                    context,
                    isEmpty: _currentValue == null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.edit,
                size: 14,
                color: ProgramTheme.textPrimary(context),
              ),
              // ⚡ Context variable picker — visible in display mode
              if (widget.programId != null &&
                  (_fieldType == 'string' ||
                      _fieldType == 'dynamic' ||
                      _fieldType == 'text')) ...[
                const SizedBox(width: 4),
                ContextVarPickerButton(
                  programId: widget.programId!,
                  node: widget.node,
                  iconSize: 14,
                  onInsert: (template) {
                    final current = _controller.text;
                    final newText = current + template;
                    _controller.text = newText;
                    _handleValueChange(newText, immediate: true);
                  },
                ),
              ],
              if (widget.showValidation) ...[
                const SizedBox(width: 4),
                FieldValidator(
                  nodeType: widget.node.type,
                  fieldName: widget.fieldName,
                  fieldValue: _currentValue,
                  showLabel: false,
                ),
              ],
            ],
          ),
        );

        Widget buildLabelChip() {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: labelBackgroundColor,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.fieldName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    softWrap: false,
                    style: SimpleProgramTheme.fieldLabelChip(context),
                  ),
                ),
                if (isRequired) ...[
                  const SizedBox(width: 4),
                  Text(
                    '*',
                    style: SimpleProgramTheme.fieldRequiredMarker(context),
                  ),
                ],
                if (metadata['default'] != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'default: ${metadata['default']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: SimpleProgramTheme.fieldDefaultBadge(context),
                    ),
                  ),
                ],
              ],
            ),
          );
        }

        return GestureDetector(
          onTap: _startEditing,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              container,
              Positioned(left: 16, top: -8, child: buildLabelChip()),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEditMode() {
    final constraints = _constraints;
    final enumConstraint = constraints.firstWhere(
      (c) => c['type'] == 'enum',
      orElse: () => null,
    );

    // Handle enum fields with dropdown
    if (enumConstraint != null) {
      return _buildEnumEditor(enumConstraint);
    }

    // Handle boolean fields with switch
    if (_fieldType.toLowerCase() == 'bool') {
      return _buildBooleanEditor();
    }

    // Handle all other fields with text input
    return _buildTextEditor();
  }

  Widget _buildEnumEditor(Map<String, dynamic> enumConstraint) {
    final values = enumConstraint['values'] as List;
    final stringValues = values.map((v) => v.toString()).toList();
    final currentValue = _currentValue?.toString();

    final selectedValue = stringValues.contains(currentValue)
        ? currentValue
        : null;

    return Container(
      width: widget.width,
      padding: widget.padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RetroDropdown<String>(
            value: selectedValue,
            width: double.infinity,
            label: widget.fieldName.toUpperCase(),
            hintText: 'Select ${widget.fieldName}',
            items: stringValues.map((value) {
              return RetroDropdownItem<String>(value: value, label: value);
            }).toList(),
            onChanged: (value) {
              if (value == null) return;
              _handleValueChange(value, immediate: true);
              _stopEditing(saveChanges: false);
            },
          ),
          if (widget.showValidation) ...[
            const SizedBox(height: 8),
            FieldValidator(
              nodeType: widget.node.type,
              fieldName: widget.fieldName,
              fieldValue: selectedValue,
              showLabel: true,
            ),
          ],
          const SizedBox(height: 12),
          _buildEditActions(),
        ],
      ),
    );
  }

  Widget _buildBooleanEditor() {
    final value = _currentValue is bool ? _currentValue : false;

    return Container(
      width: widget.width,
      padding: widget.padding ?? const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: SimpleProgramTheme.fieldBorder(context),
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fieldName.toUpperCase(),
            style: SimpleProgramTheme.fieldBooleanTitle(context),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: Text(
              'Enable ${widget.fieldName}',
              style: SimpleProgramTheme.fieldSwitchLabel(context),
            ),
            value: value,
            onChanged: (newValue) {
              widget.onFieldChanged(widget.fieldName, newValue);
              _stopEditing(saveChanges: false);
            },
            contentPadding: EdgeInsets.zero,
          ),
          _buildEditActions(),
        ],
      ),
    );
  }

  Widget _buildTextEditor() {
    final constraints = _constraints;
    final urlConstraint = constraints.any((c) => c['type'] == 'url');

    // Determine if this should be multiline
    final isMultiline =
        widget.maxLines != null && widget.maxLines! > 1 ||
        widget.fieldName.toLowerCase().contains('prompt') ||
        widget.fieldName.toLowerCase().contains('text') ||
        widget.fieldName.toLowerCase().contains('template') ||
        _fieldType == 'map' ||
        _fieldType == 'list';

    // Build the suffix icon row (validator + optional context var picker)
    Widget? buildSuffix() {
      final hasPicker =
          widget.programId != null &&
          (_fieldType == 'string' ||
              _fieldType == 'dynamic' ||
              _fieldType == 'text');
      final hasValidator = widget.showValidation;

      if (!hasPicker && !hasValidator) return null;

      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasValidator)
            FieldValidator(
              nodeType: widget.node.type,
              fieldName: widget.fieldName,
              fieldValue: _currentValue,
              showLabel: false,
            ),
          if (hasPicker)
            ContextVarPickerButton(
              programId: widget.programId!,
              node: widget.node,
              onInsert: (template) {
                // Insert at cursor or append
                final selection = _controller.selection;
                final text = _controller.text;
                final isCollapsed = selection.isValid && selection.isCollapsed;
                final pos = isCollapsed ? selection.baseOffset : text.length;
                final newText =
                    text.substring(0, pos) +
                    template +
                    text.substring(isCollapsed ? pos : text.length);
                _controller.value = TextEditingValue(
                  text: newText,
                  selection: TextSelection.collapsed(
                    offset: pos + template.length,
                  ),
                );
                _handleValueChange(newText, immediate: true);
              },
            ),
        ],
      );
    }

    return Container(
      width: widget.width,
      padding: widget.padding ?? const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: SimpleProgramTheme.fieldBorder(context),
          width: 2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BaseInput(
            controller: _controller,
            labelText: widget.fieldName,
            hintText: _getHintText(),
            maxLines: isMultiline ? (widget.maxLines ?? 3) : 1,
            keyboardType: _getKeyboardType() ?? TextInputType.text,
            prefixIcon: urlConstraint ? const Icon(Icons.link, size: 16) : null,
            onChanged: widget.autoSave ? _handleValueChange : null,
            onSubmitted: (value) => _handleValueChange(value, immediate: true),
            suffixIcon: buildSuffix(),
          ),
          const SizedBox(height: 8),
          _buildEditActions(),
          if (_fieldType == 'map' || _fieldType == 'list') ...[
            const SizedBox(height: 4),
            Text(
              _fieldType == 'map'
                  ? 'Enter valid JSON object'
                  : 'Enter valid JSON array',
              style: SimpleProgramTheme.fieldHintSmall(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEditActions() {
    return Row(
      children: [
        Expanded(
          child: BaseButton(
            text: 'Cancel',
            icon: AppIcons.trash,
            width: double.infinity,
            height: 36,
            onPressed: () => _stopEditing(saveChanges: false),
            primaryColor: Colors.grey,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: BaseButton(
            text: 'Save',
            icon: AppIcons.save,
            width: double.infinity,
            height: 36,
            onPressed: () => _stopEditing(saveChanges: true),
            primaryColor: SimpleProgramTheme.editorAccent(context),
          ),
        ),
      ],
    );
  }

  String _getHintText() {
    switch (_fieldType.toLowerCase()) {
      case 'string':
        final constraints = _constraints;
        if (constraints.any((c) => c['type'] == 'url')) {
          return 'https://example.com';
        }
        return 'Enter ${widget.fieldName}';
      case 'int':
        return 'Enter integer';
      case 'double':
      case 'num':
        return 'Enter number';
      case 'map':
        return '{"key": "value"}';
      case 'list':
        return '["item1", "item2"]';
      default:
        return 'Enter ${widget.fieldName}';
    }
  }

  TextInputType? _getKeyboardType() {
    switch (_fieldType.toLowerCase()) {
      case 'int':
        return TextInputType.number;
      case 'double':
      case 'num':
        return const TextInputType.numberWithOptions(decimal: true);
      case 'string':
        final constraints = _constraints;
        if (constraints.any((c) => c['type'] == 'url')) {
          return TextInputType.url;
        }
        return TextInputType.text;
      default:
        return TextInputType.text;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: _isEditing ? _buildEditMode() : _buildDisplayMode(),
    );
  }
}

/// Compact version of InlineEditableField for use in tight spaces
class CompactInlineEditableField extends ConsumerWidget {
  final SimpleNode node;
  final String fieldName;
  final InlineFieldChangeCallback onFieldChanged;
  final double? width;

  const CompactInlineEditableField({
    super.key,
    required this.node,
    required this.fieldName,
    required this.onFieldChanged,
    this.width = 120,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metadata = ProgramConstants.getFieldMetadata(node.type, fieldName);
    final currentValue = node.config[fieldName];
    final constraints = metadata['constraints'] as List? ?? [];
    final enumConstraint = constraints.firstWhere(
      (c) => c['type'] == 'enum',
      orElse: () => null,
    );

    if (enumConstraint != null) {
      return SizedBox(
        width: width,
        child: DropdownButtonFormField<String>(
          initialValue:
              enumConstraint['values'].contains(currentValue?.toString())
              ? currentValue?.toString()
              : null,
          decoration: InputDecoration(
            labelText: fieldName,
            border: const OutlineInputBorder(),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 4,
            ),
          ),
          items: (enumConstraint['values'] as List).map((value) {
            return DropdownMenuItem<String>(
              value: value.toString(),
              child: Text(
                value.toString(),
                style: SimpleProgramTheme.compactDropdownItem(context),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (value) => onFieldChanged(fieldName, value),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: TextField(
        controller: TextEditingController(text: currentValue?.toString() ?? ''),
        decoration: InputDecoration(
          labelText: fieldName,
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 4,
          ),
        ),
        style: SimpleProgramTheme.compactDropdownItem(context),
        onSubmitted: (value) => onFieldChanged(fieldName, value),
      ),
    );
  }
}
