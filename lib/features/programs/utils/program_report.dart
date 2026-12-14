import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/services/programs_publish_service.dart';
import 'package:noa/services/safety_service.dart';
import 'package:noa/widgets/components/report_dialog.dart';

final _log = Logger('ProgramReport');

/// Reports the Store listing [storeProgramId] (named [name]). When the
/// player has [installedCopy] in their Library, the dialog offers to remove
/// it too (ticked by default). True when the report was sent.
Future<bool> reportStoreProgram(
  BuildContext context,
  WidgetRef ref, {
  required String storeProgramId,
  required String name,
  String? description,
  Program? installedCopy,
}) async {
  final result = await ReportDialog.show(
    context,
    title: 'Report mini app',
    removeOptionLabel: installedCopy == null
        ? null
        : 'Also remove from my Library',
  );
  if (result == null) {
    return false;
  }
  try {
    await ref
        .read(safetyServiceProvider)
        .reportProgram(
          programId: storeProgramId,
          reason: result.reason,
          note: result.note,
          snapshot: ReportSnapshot(name: name, text: description),
        );
  } catch (e) {
    _log.warning('report program $storeProgramId failed: $e');
    if (context.mounted) {
      showToast(
        reportFailureMessage(e, target: ReportTargetType.program),
        context,
        kind: AppToastKind.error,
      );
    }
    return false;
  }
  final copy = installedCopy;
  if (result.alsoRemove && copy != null) {
    try {
      await ref
          .read(programsPublishServiceProvider)
          .deleteProgram(programId: copy.id);
    } catch (e) {
      _log.warning('remove installed copy ${copy.id} failed: $e');
    }
    ref.read(programsNotifierProvider.notifier).removeProgram(copy.id);
  }
  if (context.mounted) {
    showToast('Report sent', context, kind: AppToastKind.success);
  }
  return true;
}
