import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

import '../simple_graph.dart';
import 'inline_editable_field.dart';

/// Configuration for field grouping and display
class FieldSectionConfig {
  final String title;
  final List<String> fields;
  final bool isRequired;
  final bool initiallyExpanded;
  final int maxFieldsBeforeCollapse;
  final IconData? icon;
  final Color? accentColor;

  const FieldSectionConfig({
    required this.title,
    required this.fields,
    this.isRequired = false,
    this.initiallyExpanded = true,
    this.maxFieldsBeforeCollapse = 3,
    this.icon,
    this.accentColor,
  });
}

/// Callback type for field value changes with validation support
typedef NodeFieldChangeCallback = void Function(
  String fieldName,
  dynamic value,
);

/// Collapsible section for editing node configuration fields with retro animations
class CollapsibleNodeFieldsSection extends ConsumerStatefulWidget {
  final SimpleNode node;
  final NodeFieldChangeCallback onFieldChanged;
  final bool autoSave;
  final Duration debounceDuration;
  final bool showValidation;
  final EdgeInsets? padding;
  final String? sectionTitle;
  final List<FieldSectionConfig>? customSections;
  final bool enableSmartGrouping;
  final bool showFieldCount;
  final VoidCallback? onExpandedChanged;

  /// When true, renders all fields as a single flat list with no section headers.
  final bool flatMode;

  /// Fields to hide from the flat list (e.g. ['category']).
  final Set<String> hiddenFields;

  /// When provided, enables the context-variable picker button on text fields.
  final String? programId;

  const CollapsibleNodeFieldsSection({
    super.key,
    required this.node,
    required this.onFieldChanged,
    this.autoSave = true,
    this.debounceDuration = const Duration(milliseconds: 500),
    this.showValidation = true,
    this.padding,
    this.sectionTitle,
    this.customSections,
    this.enableSmartGrouping = true,
    this.showFieldCount = true,
    this.onExpandedChanged,
    this.flatMode = false,
    this.hiddenFields = const {'category'},
    this.programId,
  });

  @override
  ConsumerState<CollapsibleNodeFieldsSection> createState() =>
      _CollapsibleNodeFieldsSectionState();
}

class _CollapsibleNodeFieldsSectionState
    extends ConsumerState<CollapsibleNodeFieldsSection>
    with TickerProviderStateMixin {
  // Animation controllers for different sections
  final Map<String, AnimationController> _animationControllers = {};
  final Map<String, Animation<double>> _sizeAnimations = {};
  final Map<String, Animation<double>> _iconRotations = {};
  final Map<String, Animation<double>> _contentOpacities = {};

  // Expansion state for each section
  final Map<String, bool> _expansionStates = {};

  // "Show more" state for sections with many fields
  final Map<String, bool> _showMoreStates = {};

  // Debounce timer for field changes
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _initializeSections();
  }

  @override
  void didUpdateWidget(CollapsibleNodeFieldsSection oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Reinitialize if node type changed
    if (oldWidget.node.type != widget.node.type) {
      _disposeSections();
      _initializeSections();
    }
  }

  @override
  void dispose() {
    _disposeSections();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _initializeSections() {
    final sections = _getFieldSections();

    for (final section in sections) {
      final sectionId = section.title.toLowerCase().replaceAll(' ', '_');

      // Create animation controller
      final controller = AnimationController(
        duration: const Duration(milliseconds: 400),
        vsync: this,
      );
      _animationControllers[sectionId] = controller;

      // Setup animations
      _sizeAnimations[sectionId] = CurvedAnimation(
        parent: controller,
        curve: const RetroStepCurve(steps: 12),
      );

      _iconRotations[sectionId] =
          Tween<double>(
            begin: 0.0,
            end: 0.5, // 180 degrees
          ).animate(
            CurvedAnimation(
              parent: controller,
              curve: const RetroStepCurve(steps: 8),
            ),
          );

      _contentOpacities[sectionId] = Tween<double>(begin: 0.0, end: 1.0)
          .animate(
            CurvedAnimation(
              parent: controller,
              curve: const Interval(0.6, 1.0, curve: RetroStepCurve(steps: 6)),
            ),
          );

      // Set initial expansion state
      _expansionStates[sectionId] = section.initiallyExpanded;
      _showMoreStates[sectionId] = false;

      if (section.initiallyExpanded) {
        controller.value = 1.0;
      }
    }
  }

  void _disposeSections() {
    for (final controller in _animationControllers.values) {
      controller.dispose();
    }
    _animationControllers.clear();
    _sizeAnimations.clear();
    _iconRotations.clear();
    _contentOpacities.clear();
    _expansionStates.clear();
    _showMoreStates.clear();
  }

  /// Get field sections based on node schema or custom configuration
  List<FieldSectionConfig> _getFieldSections() {
    if (widget.customSections != null) {
      return widget.customSections!;
    }

    final schema = ProgramConstants.getNodeSchema(widget.node.type);
    final requiredFields = List<String>.from(
      schema['requiredFields'] as List<String>? ?? [],
    );
    final optionalFields = _filterOptionalFields(
      List<String>.from(schema['optionalFields'] as List<String>? ?? []),
    );

    final sections = <FieldSectionConfig>[];

    // Required fields section
    if (requiredFields.isNotEmpty) {
      sections.add(
        FieldSectionConfig(
          title: 'Required Configuration',
          fields: requiredFields,
          isRequired: true,
          initiallyExpanded: true,
          maxFieldsBeforeCollapse: 4,
          icon: Icons.star,
          accentColor: ProgramTheme.error,
        ),
      );
    }

    // Optional fields section
    if (optionalFields.isNotEmpty) {
      sections.add(
        FieldSectionConfig(
          title: 'Optional Settings',
          fields: optionalFields,
          isRequired: false,
          initiallyExpanded: optionalFields.length <= 3,
          maxFieldsBeforeCollapse: 3,
          icon: Icons.tune,
          accentColor: ProgramTheme.editorAccentLight,
        ),
      );
    }

    // Advanced fields section (if smart grouping enabled)
    if (widget.enableSmartGrouping && optionalFields.isNotEmpty) {
      final advancedFields = optionalFields
          .where(
            (field) =>
                field.toLowerCase().contains('advanced') ||
                field.toLowerCase().contains('timeout') ||
                field.toLowerCase().contains('retry') ||
                field.toLowerCase().contains('debug') ||
                field.toLowerCase().contains('verbose'),
          )
          .toList();

      if (advancedFields.isNotEmpty) {
        // Remove advanced fields from optional section
        final basicOptionalFields = optionalFields
            .where((field) => !advancedFields.contains(field))
            .toList();

        // Update optional section to only have basic fields
        if (sections.isNotEmpty && sections.last.title == 'Optional Settings') {
          if (basicOptionalFields.isEmpty) {
            sections.removeLast();
          } else {
            sections[sections.length - 1] = FieldSectionConfig(
              title: 'Optional Settings',
              fields: basicOptionalFields,
              isRequired: false,
              initiallyExpanded: basicOptionalFields.length <= 3,
              maxFieldsBeforeCollapse: 3,
              icon: Icons.tune,
              accentColor: ProgramTheme.editorAccentLight,
            );
          }
        }

        // Add advanced section
        sections.add(
          FieldSectionConfig(
            title: 'Advanced Options',
            fields: advancedFields,
            isRequired: false,
            initiallyExpanded: false,
            maxFieldsBeforeCollapse: 2,
            icon: Icons.settings,
            accentColor: Colors.purple.shade700,
          ),
        );
      }
    }

    return sections;
  }

  List<String> _filterOptionalFields(List<String> optionalFields) {
    if (optionalFields.isEmpty) return optionalFields;

    switch (widget.node.type) {
      case NodeTypeIds.deviceControl:
        final category = DeviceCategory.fromString(
          widget.node.config[NodeFieldKeys.category]?.toString(),
        );
        return optionalFields.where((field) {
          final relevant = _isDeviceControlFieldRelevant(field, category);
          return relevant || _fieldHasValue(field);
        }).toList();
      default:
        return optionalFields;
    }
  }

  bool _isDeviceControlFieldRelevant(
    String fieldName,
    DeviceCategory? category,
  ) {
    if (category == null) return false;

    switch (category) {
      case DeviceCategory.display:
        return const {
          NodeFieldKeys.displayAction,
          NodeFieldKeys.text,
          NodeFieldKeys.richText,
          NodeFieldKeys.duration,
        }.contains(fieldName);
      case DeviceCategory.camera:
        return const {
          NodeFieldKeys.cameraAction,
          NodeFieldKeys.captureFormat,
        }.contains(fieldName);
      case DeviceCategory.microphone:
        return const {
          NodeFieldKeys.audioAction,
          NodeFieldKeys.recordDuration,
          'audioFile',
          NodeFieldKeys.returnAudioBytes,
        }.contains(fieldName);
      case DeviceCategory.imu:
      case DeviceCategory.battery:
      case DeviceCategory.connectivity:
      case DeviceCategory.location:
        return false;
    }
  }

  bool _fieldHasValue(String fieldName) {
    final value = widget.node.config[fieldName];
    if (value == null) return false;

    if (value is String) {
      return value.trim().isNotEmpty;
    }

    if (value is Iterable) {
      return value.isNotEmpty;
    }

    if (value is Map) {
      return value.isNotEmpty;
    }

    return true;
  }

  /// Get fields that should be visible based on "show more" state
  List<String> _getVisibleFields(FieldSectionConfig section) {
    final sectionId = section.title.toLowerCase().replaceAll(' ', '_');
    final showMore = _showMoreStates[sectionId] ?? false;

    if (showMore || section.fields.length <= section.maxFieldsBeforeCollapse) {
      return section.fields;
    }

    return section.fields.take(section.maxFieldsBeforeCollapse).toList();
  }

  /// Toggle expansion state for a section
  void _toggleExpansion(String sectionId) {
    final controller = _animationControllers[sectionId];
    if (controller == null) return;

    setState(() {
      _expansionStates[sectionId] = !(_expansionStates[sectionId] ?? false);

      if (_expansionStates[sectionId]!) {
        controller.forward();
      } else {
        controller.reverse();
      }
    });

    widget.onExpandedChanged?.call();
  }

  /// Toggle show more state for a section
  void _toggleShowMore(String sectionId) {
    setState(() {
      _showMoreStates[sectionId] = !(_showMoreStates[sectionId] ?? false);
    });
  }

  /// Handle field value changes with debouncing
  void _handleFieldChange(String fieldName, dynamic value) {
    _debounceTimer?.cancel();

    void processChange() {
      widget.onFieldChanged(fieldName, value);
    }

    if (widget.autoSave) {
      _debounceTimer = Timer(widget.debounceDuration, processChange);
    } else {
      processChange();
    }
  }

  /// Get section summary for collapsed state
  String _getSectionSummary(FieldSectionConfig section) {
    final filledFields = section.fields.where((field) {
      final value = widget.node.config[field];
      return value != null && value.toString().isNotEmpty;
    }).length;

    final totalFields = section.fields.length;

    if (filledFields == 0) {
      return 'No fields configured';
    } else if (filledFields == totalFields) {
      return 'All fields configured';
    } else {
      return '$filledFields of $totalFields fields';
    }
  }

  /// Collect all fields from the schema, deduplicated and with hidden fields removed.
  List<String> _getAllFields() {
    final schema = ProgramConstants.getNodeSchema(widget.node.type);
    final required = List<String>.from(
      schema['requiredFields'] as List<String>? ?? [],
    );
    final optional = _filterOptionalFields(
      List<String>.from(schema['optionalFields'] as List<String>? ?? []),
    );
    final all = [...required, ...optional];
    // Deduplicate while preserving order, then remove hidden fields
    final seen = <String>{};
    return all
        .where((f) => seen.add(f) && !widget.hiddenFields.contains(f))
        .toList();
  }

  Widget _buildFlatFields() {
    final fields = _getAllFields();
    if (fields.isEmpty) {
      return Padding(
        padding: widget.padding ?? const EdgeInsets.all(16),
        child: Center(
          child: Text(
            'No configurable fields for this node type',
            style: SimpleProgramTheme.overlayEmptyState(
              context,
              color: ProgramTheme.textSecondary(context),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding:
          widget.padding ??
          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: fields
            .map(
              (fieldName) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InlineEditableField(
                  node: widget.node,
                  fieldName: fieldName,
                  onFieldChanged: _handleFieldChange,
                  autoSave: widget.autoSave,
                  debounceDuration: widget.debounceDuration,
                  showValidation: widget.showValidation,
                  width: double.infinity,
                  programId: widget.programId,
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.flatMode) {
      return _buildFlatFields();
    }

    final sections = _getFieldSections();

    if (sections.isEmpty) {
      return Container(
        padding: widget.padding ?? const EdgeInsets.all(16),
        child: Center(
          child: Text(
            'No configurable fields for this node type',
            style: SimpleProgramTheme.overlayEmptyState(
              context,
              color: ProgramTheme.textSecondary(context),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: widget.padding ?? const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Overall section title if provided
          if (widget.sectionTitle != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                widget.sectionTitle!,
                style: SimpleProgramTheme.nodeEditorHeaderTitle(context),
              ),
            ),
          ],

          // Field sections
          ...sections.map((section) => _buildFieldSection(section)),
        ],
      ),
    );
  }

  Widget _buildFieldSection(FieldSectionConfig section) {
    final sectionId = section.title.toLowerCase().replaceAll(' ', '_');
    final sizeAnimation = _sizeAnimations[sectionId];
    final iconRotation = _iconRotations[sectionId];
    final contentOpacity = _contentOpacities[sectionId];
    final controller = _animationControllers[sectionId];
    final isExpanded = _expansionStates[sectionId] ?? false;

    if (sizeAnimation == null ||
        iconRotation == null ||
        contentOpacity == null ||
        controller == null) {
      return const SizedBox.shrink();
    }

    final shouldShowContent = isExpanded || controller.value > 0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color:
                (section.accentColor ??
                        SimpleProgramTheme.editorAccent(context))
                    .withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Section header
            _buildSectionHeader(section, sectionId, iconRotation, isExpanded),

            // Expanded content with size & fade animation
            if (shouldShowContent)
              IgnorePointer(
                ignoring: !isExpanded,
                child: SizeTransition(
                  sizeFactor: sizeAnimation,
                  alignment: AlignmentDirectional.topStart,
                  child: FadeTransition(
                    opacity: contentOpacity,
                    child: _buildSectionContent(section, sectionId),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    FieldSectionConfig section,
    String sectionId,
    Animation<double> iconRotation,
    bool isExpanded,
  ) {
    return GestureDetector(
      onTap: () => _toggleExpansion(sectionId),
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            // Section icon
            if (section.icon != null) ...[
              Icon(
                section.icon,
                size: 16,
                color:
                    section.accentColor ??
                    SimpleProgramTheme.editorAccent(context),
              ),
              const SizedBox(width: 8),
            ],

            // Section title
            Expanded(
              child: Text(
                section.title,
                style: SimpleProgramTheme.sectionHeader(
                  context,
                  color: ProgramTheme.textPrimary(context),
                ),
              ),
            ),

            // Field count badge
            if (widget.showFieldCount) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color:
                      (section.accentColor ??
                              SimpleProgramTheme.editorAccent(context))
                          .withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${section.fields.length}',
                  style: SimpleProgramTheme.validationBadgeCount(
                    context,
                    color:
                        section.accentColor ??
                        SimpleProgramTheme.editorAccent(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],

            // Summary text (when collapsed)
            if (!isExpanded) ...[
              Flexible(
                child: Text(
                  _getSectionSummary(section),
                  style: SimpleProgramTheme.fieldHintSmall(context)
                      .copyWith(color: ProgramTheme.textSecondary(context)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
            ],

            // Expand/collapse icon with rotation animation
            RotationTransition(
              turns: iconRotation,
              child: SvgPicture.asset(
                'assets/icons/popup.svg',
                colorFilter: ColorFilter.mode(
                  section.accentColor ??
                      SimpleProgramTheme.editorAccent(context),
                  BlendMode.srcIn,
                ),
                height: 12,
                width: 8,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionContent(FieldSectionConfig section, String sectionId) {
    final visibleFields = _getVisibleFields(section);
    final hasMoreFields =
        section.fields.length > section.maxFieldsBeforeCollapse;
    final showMore = _showMoreStates[sectionId] ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Field list
          ...visibleFields.map(
            (fieldName) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InlineEditableField(
                node: widget.node,
                fieldName: fieldName,
                onFieldChanged: _handleFieldChange,
                autoSave: widget.autoSave,
                debounceDuration: widget.debounceDuration,
                showValidation: widget.showValidation,
                width: double.infinity,
                programId: widget.programId,
              ),
            ),
          ),

          // Show more/less button
          if (hasMoreFields) ...[
            const SizedBox(height: 8),
            Center(
              child: GestureDetector(
                onTap: () => _toggleShowMore(sectionId),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (section.accentColor ??
                                SimpleProgramTheme.editorAccent(context))
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color:
                          (section.accentColor ??
                                  SimpleProgramTheme.editorAccent(context))
                              .withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        showMore
                            ? 'Show Less'
                            : 'Show ${section.fields.length - section.maxFieldsBeforeCollapse} More',
                        style: SimpleProgramTheme.fieldHintSmall(context)
                            .copyWith(
                              fontWeight: FontWeight.w600,
                              color:
                                  section.accentColor ??
                                  SimpleProgramTheme.editorAccent(context),
                            ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        showMore ? Icons.expand_less : Icons.expand_more,
                        size: 14,
                        color:
                            section.accentColor ??
                            SimpleProgramTheme.editorAccent(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],

          // Validation summary for the section
          if (widget.showValidation) ...[
            const SizedBox(height: 8),
            _buildSectionValidationSummary(section),
          ],

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildSectionValidationSummary(FieldSectionConfig section) {
    final validationIssues = <String>[];

    // Validate the entire node and extract field-specific errors
    final nodeValidation = widget.node.validate();

    for (final fieldName in section.fields) {
      // Check if this field has validation errors in the node validation result
      final fieldErrors = nodeValidation.errors
          .where(
            (error) => error.toLowerCase().contains(fieldName.toLowerCase()),
          )
          .toList();

      if (fieldErrors.isNotEmpty) {
        validationIssues.add('$fieldName: ${fieldErrors.first}');
      }
    }

    if (validationIssues.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.red.shade200, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning, size: 14, color: Colors.red.shade700),
              const SizedBox(width: 4),
              Text(
                'Validation Issues',
                style: SimpleProgramTheme.validationGraphSectionHeader(
                  context,
                  color: ProgramTheme.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ...validationIssues
              .take(3)
              .map(
                (issue) => Padding(
                  padding: const EdgeInsets.only(left: 18, bottom: 2),
                  child: Text(
                    '• $issue',
                    style: SimpleProgramTheme.validationMessage(
                      context,
                      color: ProgramTheme.error,
                    ),
                  ),
                ),
              ),
          if (validationIssues.length > 3)
            Padding(
              padding: const EdgeInsets.only(left: 18),
              child: Text(
                '• ... and ${validationIssues.length - 3} more issues',
                style: SimpleProgramTheme.validationMessage(
                  context,
                  color: ProgramTheme.error,
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ),
        ],
      ),
    );
  }
}
