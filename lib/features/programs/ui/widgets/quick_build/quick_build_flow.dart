import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/quick_build_strings.dart';
import 'package:noa/features/programs/models/quick_build_plan.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/quick_build/quick_build_parts.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/components/base_input.dart';

/// Quick build: what starts it, what Noa does, where the answer goes, then a
/// summary with the app name. Body and footer, for the create sheet.
class QuickBuildFlow extends StatefulWidget {
  const QuickBuildFlow({
    super.key,
    required this.onCancel,
    required this.onDone,
  });

  final VoidCallback onCancel;

  /// Called with the plan and trimmed name. Returns an error for the name
  /// field, or null when the app was accepted.
  final String? Function(QuickBuildPlan plan, String name) onDone;

  @override
  State<QuickBuildFlow> createState() => _QuickBuildFlowState();
}

class _QuickBuildFlowState extends State<QuickBuildFlow> {
  static const _stepCount = 4;

  final _taskController = TextEditingController();
  final _nameController = TextEditingController();

  int _step = 0;
  QuickBuildInput? _input;
  final Set<QuickBuildOutput> _outputs = {QuickBuildOutput.halo};
  String? _nameError;

  @override
  void initState() {
    super.initState();
    _taskController.addListener(_refresh);
    _nameController.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _taskController
      ..removeListener(_refresh)
      ..dispose();
    _nameController
      ..removeListener(_onNameChanged)
      ..dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _onNameChanged() {
    setState(() => _nameError = null);
  }

  bool get _canGoOn => switch (_step) {
    0 => _input != null,
    1 => _taskController.text.trim().isNotEmpty,
    2 => _outputs.isNotEmpty,
    _ => _nameController.text.trim().isNotEmpty,
  };

  void _back() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step == 0) {
      widget.onCancel();
      return;
    }
    setState(() => _step--);
  }

  void _next() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step < _stepCount - 1) {
      setState(() => _step++);
      return;
    }
    final plan = QuickBuildPlan(
      input: _input!,
      task: _taskController.text.trim(),
      outputs: Set.of(_outputs),
    );
    final error = widget.onDone(plan, _nameController.text.trim());
    if (error != null) {
      setState(() => _nameError = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(_step),
                child: switch (_step) {
                  0 => _inputStep(),
                  1 => _taskStep(),
                  2 => _outputStep(),
                  _ => _readyStep(),
                },
              ),
            ),
          ),
        ),
        _footer(),
      ],
    );
  }

  Widget _inputStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const QuickStepHeading(
          step: 1,
          total: _stepCount,
          title: QuickBuildStrings.inputTitle,
        ),
        for (final input in QuickBuildInput.values)
          QuickOptionTile(
            icon: _inputIcon(input),
            label: QuickBuildStrings.inputLabel(input),
            detail: QuickBuildStrings.inputDetail(input),
            selected: _input == input,
            onTap: () => setState(() => _input = input),
          ),
      ],
    );
  }

  Widget _taskStep() {
    final examples = QuickBuildStrings.taskExamples(
      _input ?? QuickBuildInput.words,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const QuickStepHeading(
          step: 2,
          total: _stepCount,
          title: QuickBuildStrings.taskTitle,
        ),
        BaseInput(
          controller: _taskController,
          hintText: QuickBuildStrings.taskHint,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          backgroundColor: ProgramTheme.editorFieldBackground(context),
          borderColor: AppColors.primary.withValues(alpha: 0.4),
          focusedBorderColor: AppColors.primary,
        ),
        const SizedBox(height: 16),
        Text(
          QuickBuildStrings.taskTryLabel,
          style: ProgramTheme.metaLabel(context)
              .copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final example in examples)
              ActionChip(
                label: Text(
                  example,
                  style: ProgramTheme.chipLabel(context).copyWith(fontSize: 12),
                ),
                backgroundColor: ProgramTheme.insetSurface(context),
                side: BorderSide(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
                onPressed: () => _taskController.text = example,
              ),
          ],
        ),
      ],
    );
  }

  Widget _outputStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const QuickStepHeading(
          step: 3,
          total: _stepCount,
          title: QuickBuildStrings.outputTitle,
          hint: QuickBuildStrings.outputHint,
        ),
        for (final output in QuickBuildOutput.values)
          QuickOptionTile(
            icon: _outputIcon(output),
            label: QuickBuildStrings.outputLabel(output),
            detail: QuickBuildStrings.outputDetail(output),
            selected: _outputs.contains(output),
            multiSelect: true,
            onTap: () => setState(() {
              if (!_outputs.remove(output)) {
                _outputs.add(output);
              }
            }),
          ),
      ],
    );
  }

  Widget _readyStep() {
    final outputs = QuickBuildOutput.values
        .where(_outputs.contains)
        .map(QuickBuildStrings.outputLabel)
        .join(' + ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const QuickStepHeading(
          step: 4,
          total: _stepCount,
          title: QuickBuildStrings.readyTitle,
        ),
        QuickReadyCard(
          input: QuickBuildStrings.inputLabel(_input!),
          task: _taskController.text.trim(),
          output: outputs,
        ),
        const SizedBox(height: 20),
        BaseInput(
          controller: _nameController,
          labelText: QuickBuildStrings.nameLabel,
          hintText: QuickBuildStrings.nameHint,
          textCapitalization: TextCapitalization.words,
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
        ),
        if (_nameError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(
              _nameError!,
              style: AppTypography.body(context, fontSize: 11).copyWith(
                fontFamily: 'Courier',
                fontWeight: FontWeight.bold,
                color: Colors.redAccent,
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          QuickBuildStrings.readyNote,
          style: ProgramTheme.sheetSubtitle(context).copyWith(fontSize: 12),
        ),
      ],
    );
  }

  Widget _footer() {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final isLast = _step == _stepCount - 1;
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
            text: _step == 0
                ? QuickBuildStrings.cancel
                : QuickBuildStrings.back,
            primaryColor: Colors.grey,
            onPressed: _back,
          ),
          BaseButton(
            text: isLast ? QuickBuildStrings.make : QuickBuildStrings.next,
            primaryColor: ProgramTheme.success,
            onPressed: _canGoOn ? _next : null,
          ),
        ],
      ),
    );
  }

  static IconData _inputIcon(QuickBuildInput input) => switch (input) {
    QuickBuildInput.haloPhoto => Icons.photo_camera_outlined,
    QuickBuildInput.voice => Icons.mic_none,
    QuickBuildInput.phonePhoto => Icons.photo_library_outlined,
    QuickBuildInput.words => Icons.touch_app_outlined,
  };

  static IconData _outputIcon(QuickBuildOutput output) => switch (output) {
    QuickBuildOutput.halo => Icons.visibility_outlined,
    QuickBuildOutput.speak => Icons.volume_up_outlined,
  };
}
