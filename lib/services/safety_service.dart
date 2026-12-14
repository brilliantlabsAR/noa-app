import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';

final _log = Logger('SafetyService');

/// Support address when `/api/safety/support/` is unreachable.
const String kSupportEmailFallback = 'hello@brilliant.xyz';

/// Report / block / unblock, and the local hide that follows each.
class SafetyService {
  SafetyService(this._ref);

  final Ref _ref;

  SafetyRepository get _repo => _ref.read(safetyRepositoryProvider);

  Future<void> reportUser({
    required String userId,
    required ReportReason reason,
    String? note,
    ReportSnapshot? snapshot,
  }) {
    return _repo.report(
      targetType: ReportTargetType.user,
      targetId: userId,
      reason: reason,
      note: note,
      snapshot: snapshot,
    );
  }

  /// Reported NPC leaves this player's map at once.
  Future<void> reportNpc({
    required String npcId,
    required ReportReason reason,
    String? note,
    ReportSnapshot? snapshot,
  }) async {
    await _repo.report(
      targetType: ReportTargetType.npc,
      targetId: npcId,
      reason: reason,
      note: note,
      snapshot: snapshot,
    );
    _ref.read(safetyProvider.notifier).hideNpc(npcId);
  }

  /// A post, a reply or a DM (Posts & Chat).
  Future<void> reportSocial({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? note,
    ReportSnapshot? snapshot,
  }) {
    return _repo.report(
      targetType: targetType,
      targetId: targetId,
      reason: reason,
      note: note,
      snapshot: snapshot,
    );
  }

  /// Reported program leaves this player's store at once.
  Future<void> reportProgram({
    required String programId,
    required ReportReason reason,
    String? note,
    ReportSnapshot? snapshot,
  }) async {
    await _repo.report(
      targetType: ReportTargetType.program,
      targetId: programId,
      reason: reason,
      note: note,
      snapshot: snapshot,
    );
    _ref.read(safetyProvider.notifier).hideProgram(programId);
    _ref
        .read(publishedProgramsCatalogProvider.notifier)
        .removeProgram(programId);
  }

  Future<void> block(String userId) async {
    await _repo.block(userId);
    _ref.read(safetyProvider.notifier).markBlocked(userId);
    _ref
        .read(encounterControllerProvider.notifier)
        .endPvpWithBlockedUser(userId);
  }

  Future<void> unblock(String userId) async {
    await _repo.unblock(userId);
    _ref.read(safetyProvider.notifier).markUnblocked(userId);
  }

  /// Support address from the server, else [kSupportEmailFallback].
  Future<String> supportEmail() async {
    try {
      final email = await _repo.fetchSupportEmail();
      if (email != null) {
        return email;
      }
    } catch (e) {
      _log.fine('[SAFETY] support contact not loaded: $e');
    }
    return kSupportEmailFallback;
  }
}

/// What to tell the player when a report fails, following noaapi's
/// `POST /api/reports/` errors: 400 self-report or bad request, 403 account
/// not allowed to report, 404 content gone, 413 body over 16 KB, 429 hourly
/// report limit, 503 NPC moderation down. Every message says the report was
/// not sent; the ones the player cannot fix point to the support email.
String reportFailureMessage(
  Object error, {
  ReportTargetType target = ReportTargetType.user,
}) {
  const notSent = "Your report wasn't sent.";
  if (error is! ApiException) {
    return '$notSent Please try again.';
  }
  if (error.type == ApiExceptionType.network ||
      error.type == ApiExceptionType.timeout) {
    return "$notSent Check your connection and try again.";
  }
  final thing = switch (target) {
    ReportTargetType.user => 'account',
    ReportTargetType.npc => 'character',
    ReportTargetType.program => 'app',
    ReportTargetType.post => 'post',
    ReportTargetType.postReply => 'reply',
    ReportTargetType.dm => 'message',
  };
  final status = error.statusCode ?? 0;
  switch (status) {
    case 400:
      if (error.message.toLowerCase().contains('yourself')) {
        return "You can't report yourself.";
      }
    case 403:
      return "Your account can't send reports right now. If you think this "
          'is a mistake, email $kSupportEmailFallback.';
    case 404:
      return 'This $thing has already been removed, so there is nothing to '
          'report.';
    case 413:
      return '$notSent The note is too long. Shorten it and try again.';
    case 429:
      return "You've sent a lot of reports in the last hour. Please try "
          'again later.';
  }
  if (status >= 500) {
    return "Reporting isn't working right now. Please try again in a few "
        'minutes, or email $kSupportEmailFallback if it is urgent.';
  }
  return '$notSent Please try again.';
}

final safetyServiceProvider = Provider<SafetyService>(SafetyService.new);
