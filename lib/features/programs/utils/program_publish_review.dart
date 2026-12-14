import 'package:material_ui/material_ui.dart';
import 'package:noa/features/programs/models/program_models.dart';

/// Parsed store moderation state from API `publishStatus` / `publishRemark`.
enum ProgramStoreReviewPhase {
  draft,
  pending,
  approved,
  rejected,
  published,
  unknown,
}

/// Reads `publishStatus` from API JSON (camelCase only — no snake_case).
String publishStatusFromApiMap(Map<String, dynamic> data) {
  final raw = data['publishStatus'];
  return (raw ?? '').toString();
}

/// Reads optional moderator remark from API JSON (camelCase only).
String? publishRemarkFromApiMap(Map<String, dynamic> data) {
  final raw = data['publishRemark'];
  final s = raw?.toString().trim();
  if (s == null || s.isEmpty) {
    return null;
  }
  return s;
}

/// Merges publish/review fields from a submit-publish or GET program response.
Program mergeProgramPublishFieldsFromApi(
  Program program,
  Map<String, dynamic> data,
) {
  final nested = data['program'];
  final map = nested is Map ? Map<String, dynamic>.from(nested) : data;

  final status = publishStatusFromApiMap(map);
  final remark = publishRemarkFromApiMap(map);

  return program.copyWith(
    published: map['published'] == true ? true : program.published,
    publishStatus: status.isNotEmpty ? status : program.publishStatus,
    publishRemark: remark ?? program.publishRemark,
  );
}

ProgramStoreReviewPhase parseProgramStoreReviewPhase({
  required bool published,
  String? publishStatus,
}) {
  final raw = (publishStatus ?? '').trim().toLowerCase();
  // Moderation states before the published flag; staff approve → live on store.
  switch (raw) {
    case 'pending':
    case 'submitted':
      return ProgramStoreReviewPhase.pending;
    case 'approved':
      // Backend sets published=true when staff approves (auto-live on store).
      return ProgramStoreReviewPhase.published;
    case 'rejected':
    case 'denied':
      return ProgramStoreReviewPhase.rejected;
    case '':
    case 'draft':
      break;
    default:
      break;
  }
  if (published) {
    return ProgramStoreReviewPhase.published;
  }
  if (raw.isEmpty || raw == 'draft') {
    return ProgramStoreReviewPhase.draft;
  }
  return ProgramStoreReviewPhase.unknown;
}

ProgramStoreReviewPhase reviewPhaseForProgram(Program program) {
  return parseProgramStoreReviewPhase(
    published: program.published,
    publishStatus: program.publishStatus,
  );
}

String programStoreReviewPhaseLabel(ProgramStoreReviewPhase phase) {
  switch (phase) {
    case ProgramStoreReviewPhase.draft:
      return 'Not submitted';
    case ProgramStoreReviewPhase.pending:
      return 'Under review';
    case ProgramStoreReviewPhase.approved:
      return 'Live on store';
    case ProgramStoreReviewPhase.rejected:
      return 'Rejected';
    case ProgramStoreReviewPhase.published:
      return 'Live on store';
    case ProgramStoreReviewPhase.unknown:
      return 'Review status unknown';
  }
}

/// Compact library-card chip (null = hide).
class ProgramLibraryReviewChipStyle {
  final String label;
  final Color color;
  final IconData icon;

  const ProgramLibraryReviewChipStyle({
    required this.label,
    required this.color,
    required this.icon,
  });
}

/// Chip style for creator-owned apps in the library grid.
ProgramLibraryReviewChipStyle? programLibraryReviewChipFor(Program program) {
  if (program.forkedFromId != null) {
    return null;
  }

  switch (reviewPhaseForProgram(program)) {
    case ProgramStoreReviewPhase.pending:
      return const ProgramLibraryReviewChipStyle(
        label: 'Wait for review',
        color: Color(0xFFFF9800),
        icon: Icons.hourglass_top_rounded,
      );
    case ProgramStoreReviewPhase.approved:
      return null;
    case ProgramStoreReviewPhase.rejected:
      return const ProgramLibraryReviewChipStyle(
        label: 'Rejected',
        color: Color(0xFFEF5350),
        icon: Icons.block_flipped,
      );
    case ProgramStoreReviewPhase.draft:
    case ProgramStoreReviewPhase.published:
    case ProgramStoreReviewPhase.unknown:
      return null;
  }
}

/// True when the library card should show the review status chip.
bool programShowsLibraryReviewChip(Program program) {
  return programLibraryReviewChipFor(program) != null;
}
