import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:share_plus/share_plus.dart';

final _log = Logger('ProgramShare');

/// Whether [program] can be shared as a Store listing deeplink.
bool programIsShareable(Program program) {
  final targetId = programShareTargetId(program);
  if (targetId == null || targetId.isEmpty) {
    return false;
  }
  // Store listings and published originals; forks share via forkedFromId.
  if (program.forkedFromId != null && program.forkedFromId!.isNotEmpty) {
    return true;
  }
  return program.published;
}

/// Store program id to share (fork → original; else self when published).
String? programShareTargetId(Program program) {
  final forked = program.forkedFromId?.trim();
  if (forked != null && forked.isNotEmpty) {
    return forked;
  }
  if (program.published) {
    return program.id;
  }
  return null;
}

/// Public HTTPS URI for a Store listing.
Uri? programShareUri(Program program, {String? forceProgramId}) {
  final id = (forceProgramId != null && forceProgramId.isNotEmpty)
      ? forceProgramId
      : programShareTargetId(program);
  if (id == null || id.isEmpty) {
    return null;
  }
  final base = NoaEnvConstants.miniappShareBaseUrl;
  return Uri.parse('$base/store/$id');
}

/// Opens the OS share sheet with the MiniApp Store deeplink.
Future<bool> shareProgram(
  Program program, {
  Rect? sharePositionOrigin,
  String? forceProgramId,
}) async {
  final uri = programShareUri(program, forceProgramId: forceProgramId);
  if (uri == null) {
    return false;
  }

  HapticFeedback.lightImpact();
  // share_plus rejects text + uri together; the link is already in the text.
  final text = 'Check out ${program.name} on Noa\n$uri';
  try {
    await SharePlus.instance.share(
      ShareParams(text: text, sharePositionOrigin: sharePositionOrigin),
    );
    return true;
  } catch (e, st) {
    _log.warning('shareProgram failed: $e', e, st);
    return false;
  }
}
