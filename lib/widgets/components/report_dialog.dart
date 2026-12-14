import 'package:material_ui/material_ui.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/widgets/candy/candy.dart';

/// What the player chose in [ReportDialog].
class ReportDialogResult {
  const ReportDialogResult({
    required this.reason,
    this.note,
    this.alsoRemove = false,
  });

  final ReportReason reason;
  final String? note;

  /// The optional "also remove" box was ticked.
  final bool alsoRemove;
}

/// Report a user, NPC or program: a reason (required), an optional note,
/// and — when [removeOptionLabel] is given — a box (ticked by default) to
/// also remove the item from the player's own space.
class ReportDialog extends StatefulWidget {
  const ReportDialog({super.key, required this.title, this.removeOptionLabel});

  final String title;
  final String? removeOptionLabel;

  static Future<ReportDialogResult?> show(
    BuildContext context, {
    required String title,
    String? removeOptionLabel,
  }) {
    return showDialog<ReportDialogResult>(
      context: context,
      builder: (_) =>
          ReportDialog(title: title, removeOptionLabel: removeOptionLabel),
    );
  }

  @override
  State<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<ReportDialog> {
  // Light card, like the other dialogs and sheets.
  static const Color _background = AppColors.surfaceCardLight;
  static const Color _accent = Color(0xFF5BA4D9);

  static const Map<ReportReason, String> _labels = {
    ReportReason.offensive: 'Offensive or inappropriate',
    ReportReason.harassment: 'Harassment or bullying',
    ReportReason.hate: 'Hateful content',
    ReportReason.sexual: 'Sexual content',
    ReportReason.violence: 'Violence or threats',
    ReportReason.childSafety: 'Child safety',
    ReportReason.spam: 'Spam',
    ReportReason.impersonation: 'Pretending to be someone else',
    ReportReason.privacy: 'Shares private information',
    ReportReason.illegal: 'Illegal content',
    ReportReason.other: 'Something else',
  };

  final TextEditingController _note = TextEditingController();
  ReportReason? _reason;
  bool _alsoRemove = true;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason;
    if (reason == null) {
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context).pop(
      ReportDialogResult(
        reason: reason,
        note: note.isEmpty ? null : note,
        alsoRemove: widget.removeOptionLabel != null && _alsoRemove,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = AppTypography.body(context, color: AppColors.textPrimaryLight);
    final mutedColor = AppColors.textPrimaryLight.withValues(alpha: 0.7);
    final muted = AppTypography.body(context, color: mutedColor);
    return AlertDialog(
      backgroundColor: _background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _accent, width: 2),
      ),
      title: Text(
        widget.title,
        style: AppTypography.sectionTitle(
          context,
          fontSize: 14,
        ).copyWith(color: AppColors.textPrimaryLight),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final entry in _labels.entries)
              _ReasonRow(
                label: entry.value,
                selected: _reason == entry.key,
                accent: _accent,
                style: body,
                onTap: () => setState(() => _reason = entry.key),
              ),
            const SizedBox(height: 12),
            // The candy field used everywhere else.
            CandyFieldFace(
              child: TextField(
                controller: _note,
                maxLines: 3,
                minLines: 2,
                maxLength: 2000,
                cursorColor: AppColors.primary,
                style: AppTypography.input(
                  context,
                  color: AppColors.textOnLightIsland,
                ),
                decoration: InputDecoration(
                  hintText: 'Add details (optional)',
                  hintStyle: AppTypography.input(
                    context,
                    color: AppColors.textSecondaryLight,
                  ),
                  counterText: '',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ),
            if (widget.removeOptionLabel != null) ...[
              const SizedBox(height: 8),
              InkWell(
                onTap: () => setState(() => _alsoRemove = !_alsoRemove),
                child: Row(
                  children: [
                    Checkbox(
                      value: _alsoRemove,
                      activeColor: _accent,
                      side: const BorderSide(color: _accent),
                      onChanged: (v) =>
                          setState(() => _alsoRemove = v ?? false),
                    ),
                    Expanded(
                      child: Text(widget.removeOptionLabel!, style: body),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('Cancel', style: muted),
        ),
        TextButton(
          onPressed: _reason == null ? null : _submit,
          child: Text(
            'Report',
            style: AppTypography.body(
              context,
              color: _reason == null ? mutedColor : _accent,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.label,
    required this.selected,
    required this.accent,
    required this.style,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color accent;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: accent,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: style)),
          ],
        ),
      ),
    );
  }
}
