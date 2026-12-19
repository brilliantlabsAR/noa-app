import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/programs/constants/quick_build_strings.dart';
import 'package:noa/features/programs/models/quick_build_plan.dart';
import 'package:noa/features/programs/ui/widgets/quick_build/quick_build_flow.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';

/// The new app, plus the Quick answers when it was made in Quick mode.
class ProgramCreationResult {
  const ProgramCreationResult({required this.program, this.quickPlan});

  final Program program;
  final QuickBuildPlan? quickPlan;
}

enum _BuildMode { quick, studio }

class ProgramCreationModal extends ConsumerStatefulWidget {
  const ProgramCreationModal({super.key});

  static Future<ProgramCreationResult?> show(BuildContext context) {
    final theme = Theme.of(context);
    return showModalBottomSheet<ProgramCreationResult>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      enableDrag: true,
      isDismissible: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.transparent,
      // force full screen height so Column can pin footer to bottom
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height,
        minHeight: MediaQuery.of(context).size.height,
      ),
      builder: (_) => Theme(data: theme, child: const ProgramCreationModal()),
    );
  }

  @override
  ConsumerState<ProgramCreationModal> createState() =>
      _ProgramCreationModalState();
}

class _ProgramCreationModalState extends ConsumerState<ProgramCreationModal> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  static const _defaultIcon = '✨';

  static const List<int> _presetColors = [
    0xFF4eaef9,
    0xFF4CAF50,
    0xFF9C27B0,
    0xFFFF5252,
    0xFFFF9800,
    0xFFFFC107,
    0xFF00BCD4,
    0xFFE91E63,
    0xFF795548,
    0xFF607D8B,
    0xFF8BC34A,
    0xFF673AB7,
  ];

  int _selectedColor = _presetColors.first;
  _BuildMode _mode =
      AppStorage.isReady &&
          AppStorage.instance.getString(StorageKeys.miniAppBuildMode) ==
              _BuildMode.studio.name
      ? _BuildMode.studio
      : _BuildMode.quick;
  bool _canCreate = false;
  String? _nameError;
  String? _descriptionError;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_handleNameChange);
    _descriptionController.addListener(_handleDescriptionChange);
  }

  void _handleDescriptionChange() {
    if (_descriptionError != null) {
      setState(() => _descriptionError = null);
    }
  }

  void _handleNameChange() {
    final valid = _nameController.text.trim().isNotEmpty;
    if (valid != _canCreate || _nameError != null) {
      setState(() {
        _canCreate = valid;
        _nameError = null; // Clear error when user types
      });
    }
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_handleNameChange)
      ..dispose();
    _descriptionController
      ..removeListener(_handleDescriptionChange)
      ..dispose();
    super.dispose();
  }

  void _setMode(_BuildMode mode) {
    if (mode == _mode) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _mode = mode);
    if (!AppStorage.isReady) {
      return;
    }
    unawaited(
      AppStorage.instance.setString(StorageKeys.miniAppBuildMode, mode.name),
    );
  }

  Program _newProgram(String name, String description) {
    final now = DateTime.now();
    return Program(
      id: now.millisecondsSinceEpoch.toString(),
      name: name,
      description: description,
      icon: _defaultIcon,
      color: _selectedColor,
      active: true,
      favorite: false,
      createdAt: now,
      updatedAt: now,
    );
  }

  String _duplicateNameError(String name) =>
      'An app named "$name" already exists!';

  /// Quick mode: the task is the description. Returns a name error or null.
  String? _createQuickProgram(QuickBuildPlan plan, String name) {
    final isDuplicate = ref
        .read(programsNotifierProvider.notifier)
        .isNameDuplicate(name);
    if (isDuplicate) {
      return _duplicateNameError(name);
    }
    Navigator.pop(
      context,
      ProgramCreationResult(
        program: _newProgram(name, plan.task),
        quickPlan: plan,
      ),
    );
    return null;
  }

  void _createProgram() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final name = _nameController.text.trim();
    final description = _descriptionController.text.trim();
    final isDuplicate = ref
        .read(programsNotifierProvider.notifier)
        .isNameDuplicate(name);

    if (isDuplicate || description.isEmpty) {
      setState(() {
        _nameError = isDuplicate ? _duplicateNameError(name) : null;
        _descriptionError = description.isEmpty
            ? 'Add a short description of what your app does.'
            : null;
      });
      return;
    }

    Navigator.pop(
      context,
      ProgramCreationResult(program: _newProgram(name, description)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final headerOffset = mediaQuery.viewPadding.top + 100.0;
    final keyboardInset = mediaQuery.viewInsets.bottom;

    return SizedBox(
      height: mediaQuery.size.height,
      child: Column(
        children: [
          // ── Transparent tap zone ──────────────────────────────────────────
          // Tapping here (above the sheet, showing the Noa header) dismisses
          // the keyboard first, then pops the modal.
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.of(context).pop();
            },
            child: SizedBox(height: headerOffset, width: double.infinity),
          ),

          // ── Modal sheet ───────────────────────────────────────────────────
          Expanded(
            child: GestureDetector(
              // Tap anywhere inside the sheet (outside text fields) = unfocus
              behavior: HitTestBehavior.translucent,
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              child: Container(
                decoration: BoxDecoration(
                  color: ProgramTheme.modalBackground(context),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  border: Border.all(
                    color: AppColors.overlayBubbleBorder,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    _buildHeader(),
                    if (_mode == _BuildMode.quick)
                      Expanded(
                        child: QuickBuildFlow(
                          onCancel: () => Navigator.pop(context),
                          onDone: _createQuickProgram,
                        ),
                      )
                    else ...[
                      Expanded(child: _buildScrollableContent()),
                      _buildFooter(),
                    ],
                    // Keyboard spacer — animates footer up when keyboard appears
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      curve: Curves.easeOut,
                      height: keyboardInset,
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

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.primary.withValues(alpha: 0.25)),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.textSecondary(context),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'CREATE NEW APP',
            style: ProgramTheme.sheetTitle(context).copyWith(
              fontSize: AppConstants.getResponsiveFontSize(16, context),
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 14),
          SlidingPillSegmentedControl<_BuildMode>(
            segments: const [
              PillSegment(
                value: _BuildMode.quick,
                label: QuickBuildStrings.modeQuick,
              ),
              PillSegment(
                value: _BuildMode.studio,
                label: QuickBuildStrings.modeStudio,
              ),
            ],
            selected: _mode,
            onSelected: _setMode,
          ),
          const SizedBox(height: 8),
          Text(
            _mode == _BuildMode.quick
                ? QuickBuildStrings.quickSubtitle
                : QuickBuildStrings.studioSubtitle,
            textAlign: TextAlign.center,
            style: ProgramTheme.sheetSubtitle(context)
                .copyWith(fontSize: AppConstants.getBodySize(context)),
          ),
        ],
      ),
    ).retro(RetroAnimationStyle.pixelPop, duration: 400.ms);
  }

  Widget _buildScrollableContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            BaseInput(
              controller: _nameController,
              labelText: 'App Name',
              hintText: 'Enter app name',
              prefixIcon: Icon(
                Icons.label_outline,
                color: AppColors.textSecondary(context),
              ),
              backgroundColor: ProgramTheme.editorFieldBackground(context),
              borderColor: _nameError != null
                  ? Colors.redAccent
                  : AppColors.primary.withValues(alpha: 0.4),
              focusedBorderColor: _nameError != null
                  ? Colors.redAccent
                  : AppColors.primary,
            ).retro(RetroAnimationStyle.fadePixel, delay: 100.ms),
            if (_nameError != null) _buildFieldError(_nameError!),
            const SizedBox(height: 20),
            BaseInput(
              controller: _descriptionController,
              labelText: 'Description',
              hintText: 'What does this app do?',
              prefixIcon: Icon(
                Icons.description_outlined,
                color: AppColors.textSecondary(context),
              ),
              maxLines: 1,
              backgroundColor: ProgramTheme.editorFieldBackground(context),
              borderColor: _descriptionError != null
                  ? Colors.redAccent
                  : AppColors.primary.withValues(alpha: 0.4),
              focusedBorderColor: _descriptionError != null
                  ? Colors.redAccent
                  : AppColors.primary,
            ).retro(RetroAnimationStyle.fadePixel, delay: 200.ms),
            if (_descriptionError != null) _buildFieldError(_descriptionError!),
            const SizedBox(height: 24),
            _buildColorPicker(),
          ],
        ),
      ),
    );
  }

  /// Red line under a field, shared by name and description.
  Widget _buildFieldError(String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: AppTypography.body(context, fontSize: 11).copyWith(
            fontFamily: 'Courier',
            fontWeight: FontWeight.bold,
            color: Colors.redAccent,
          ),
        ),
      ),
    );
  }

  Widget _buildColorPicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'COLOR',
          style: ProgramTheme.metaLabel(context).copyWith(
            fontWeight: FontWeight.bold,
            fontSize: AppConstants.getSubtitleSize(context),
            color: ProgramTheme.textPrimary(context),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: ProgramTheme.insetSurface(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          ),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _presetColors.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemBuilder: (_, i) {
              final color = _presetColors[i];
              final selected = color == _selectedColor;
              return GestureDetector(
                onTap: () => setState(() => _selectedColor = color),
                child: AnimatedContainer(
                  duration: 200.ms,
                  decoration: BoxDecoration(
                    color: Color(color),
                    borderRadius: BorderRadius.circular(8),
                    border: selected
                        ? Border.all(color: Colors.white, width: 2.5)
                        : null,
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: Color(color).withValues(alpha: 0.5),
                              blurRadius: 10,
                            ),
                          ]
                        : null,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ).retro(RetroAnimationStyle.fadePixel, delay: 300.ms);
  }

  Widget _buildFooter() {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.95),
        border: Border(
          top: BorderSide(color: AppColors.primary.withValues(alpha: 0.25)),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          BaseButton(
            text: 'Cancel',
            primaryColor: Colors.grey,
            onPressed: () => Navigator.pop(context),
          ),
          BaseButton(
            text: 'Create',
            primaryColor: ProgramTheme.success,
            onPressed: _canCreate ? _createProgram : null,
          ),
        ],
      ),
    ).retro(RetroAnimationStyle.fadePixel, delay: 400.ms);
  }
}
