import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/ui/widgets/program_library_store_footer.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';

/// Banner-style review status shown **below** the program description on
/// creator-owned library cards for pending, approved, and rejected programs.
class ProgramLibraryReviewStatusBanner extends StatelessWidget {
  final Program program;

  const ProgramLibraryReviewStatusBanner({super.key, required this.program});

  @override
  Widget build(BuildContext context) {
    final style = programLibraryReviewChipFor(program);
    if (style == null) {
      return const SizedBox.shrink();
    }

    final phase = reviewPhaseForProgram(program);
    final showRejectionInfo =
        phase == ProgramStoreReviewPhase.rejected &&
        (program.publishRemark?.trim().isNotEmpty ?? false);

    final bg = style.color.withValues(alpha: 0.12);
    final border = style.color.withValues(alpha: 0.32);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: showRejectionInfo
            ? () {
                HapticFeedback.lightImpact();
                showPublishRejectionDialog(context, program);
              }
            : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: border, width: 1.5),
          ),
          child: Row(
            children: [
              Icon(style.icon, size: 14, color: style.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  style.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ProgramTheme.reviewBannerLabel(context).copyWith(
                    color: ProgramTheme.textPrimary(context),
                    fontFamily: 'Courier',
                  ),
                ),
              ),
              if (showRejectionInfo)
                Icon(Icons.info_outline_rounded, size: 16, color: style.color),
            ],
          ),
        ),
      ),
    );
  }
}
