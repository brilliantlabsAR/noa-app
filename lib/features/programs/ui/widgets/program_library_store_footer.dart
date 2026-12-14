import 'package:material_ui/material_ui.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/models/program_models.dart';

/// Shows moderator rejection feedback when the user taps the info icon.
void showPublishRejectionDialog(BuildContext context, Program program) {
  final remark = program.publishRemark?.trim();

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: ProgramTheme.dialogBackground(context),
      title: Row(
        children: [
          Icon(Icons.block_flipped, color: ProgramTheme.errorIcon, size: 22),
          SizedBox(width: 8),
          Text('Review rejected'),
        ],
      ),
      content: Text(
        remark != null && remark.isNotEmpty
            ? remark
            : 'No rejection reason was provided. You can edit your mini-app and '
                  'submit it for review again.',
        style: ProgramTheme.dialogBody(context).copyWith(
          fontFamily: 'Courier',
          color: ProgramTheme.textPrimary(context),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
