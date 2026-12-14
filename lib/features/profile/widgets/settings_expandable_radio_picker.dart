import 'package:material_ui/material_ui.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';

/// One selectable row in [SettingsExpandableRadioPicker].
class SettingsRadioChoice {
  const SettingsRadioChoice({required this.id, required this.label});

  final String id;
  final String label;
}

/// Collapsed: label + current selection. Expanded: radio list (agent-style).
class SettingsExpandableRadioPicker extends StatefulWidget {
  const SettingsExpandableRadioPicker({
    super.key,
    required this.title,
    required this.selectedLabel,
    required this.choices,
    required this.selectedId,
    required this.onSelected,
    this.isLoading = false,
    this.isSaving = false,
    this.emptyMessage,
    this.selectionNote,
  });

  final String title;
  final String selectedLabel;
  final List<SettingsRadioChoice> choices;
  final String? selectedId;
  final ValueChanged<SettingsRadioChoice> onSelected;
  final bool isLoading;
  final bool isSaving;
  final String? emptyMessage;

  /// Muted line under [selectedLabel] (e.g. BYOK overrides classic agent for voice).
  final String? selectionNote;

  @override
  State<SettingsExpandableRadioPicker> createState() =>
      _SettingsExpandableRadioPickerState();
}

class _SettingsExpandableRadioPickerState
    extends State<SettingsExpandableRadioPicker>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  late final AnimationController _chevronCtrl;

  @override
  void initState() {
    super.initState();
    _chevronCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      value: 0,
    );
  }

  @override
  void dispose() {
    _chevronCtrl.dispose();
    super.dispose();
  }

  void _toggle() {
    if (widget.isLoading) {
      return;
    }
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _chevronCtrl.forward();
    } else {
      _chevronCtrl.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = SettingsTheme.accent(context);
    final muted = SettingsTheme.muted(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: SettingsTheme.pickerHeading(context),
                        ),
                        const SizedBox(height: 6),
                        if (widget.isLoading)
                          SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accent,
                            ),
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.selectedLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: SettingsTheme.pickerValue(context),
                              ),
                              if (widget.selectionNote != null &&
                                  widget.selectionNote!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  widget.selectionNote!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: SettingsTheme.caption(context),
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                  RotationTransition(
                    turns: Tween<double>(
                      begin: 0,
                      end: 0.5,
                    ).animate(_chevronCtrl),
                    child: Icon(Icons.expand_more, color: muted, size: 22),
                  ),
                ],
              ),
            ),
          ),
        ),
        ClipRect(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _expanded
                ? _buildOptions(context, accent)
                : const SizedBox.shrink(),
          ),
        ),
        if (widget.isSaving) const LinearProgressIndicator(),
      ],
    );
  }

  Widget _buildOptions(BuildContext context, Color accent) {
    if (widget.choices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(
          widget.emptyMessage ?? 'Nothing available',
          style: SettingsTheme.caption(context),
        ),
      );
    }

    final disabled = widget.isSaving;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        children: [
          for (final choice in widget.choices)
            InkWell(
              onTap: disabled || choice.id == widget.selectedId
                  ? null
                  : () {
                      widget.onSelected(choice);
                      _toggle();
                    },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 4,
                ),
                child: Row(
                  children: [
                    RadioGroup<String>(
                      groupValue: widget.selectedId,
                      onChanged: (_) {
                        widget.onSelected(choice);
                        if (_expanded) {
                          _toggle();
                        }
                      },
                      child: Radio<String>(
                        value: choice.id,
                        enabled: !disabled,
                        activeColor: accent,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        choice.label,
                        style: SettingsTheme.optionLabel(
                          context,
                          selected: choice.id == widget.selectedId,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
