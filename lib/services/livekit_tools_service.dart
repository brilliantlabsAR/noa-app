import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/providers/program_index_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/services/program_run_preparer.dart';
import 'package:noa/features/programs/services/program_run_result.dart';
import 'package:noa/features/programs/utils/miniapp_job_payload.dart';
import 'package:noa/features/programs/services/program_run_reporter.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'livekit_tools_service.g.dart';

final _log = Logger('LivekitToolsService');

@Riverpod(keepAlive: true)
class LivekitToolsService extends _$LivekitToolsService {
  @override
  void build() {}

  String? _getCurrentUserId() {
    return ref.read(appStateManagerProvider).userId;
  }

  Future<String> processVibeCode(String raw) async {
    _log.info('Processing vibe_code (${raw.length} bytes)');

    Map<String, dynamic>? jsonPayload;
    try {
      jsonPayload = json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      jsonPayload = null;
    }

    final payloadText = (jsonPayload?['payload']?.toString() ?? raw).trim();
    final programName =
        jsonPayload?['programName']?.toString().trim() ??
        MiniappJobPayload.programNameFromDescription(payloadText);
    final notes = jsonPayload?['notes']?.toString();
    // "Edit my app": the agent names the app; noaapi cuts a new version.
    final programId = jsonPayload?['programId']?.toString().trim();

    final String? uid = _getCurrentUserId();
    if (uid == null || uid.isEmpty) {
      _log.warning('vibe_code ignored: no authenticated user');
      return 'NO_AUTH';
    }

    final tempId = 'local_${DateTime.now().millisecondsSinceEpoch}';
    ref
        .read(pendingProgramsNotifierProvider.notifier)
        .addLocalPlaceholder(tempId, payloadText);

    try {
      final programsRepo = ref.read(programsRepositoryProvider);
      final result = await programsRepo.createMiniappRequest(
        programName: programName,
        description: payloadText,
        notes: notes?.isNotEmpty == true ? notes : null,
        programId: programId?.isNotEmpty == true ? programId : null,
      );

      ref
          .read(pendingProgramsNotifierProvider.notifier)
          .confirmCreateRequest(tempId: tempId, result: result);

      return 'OK';
    } catch (e) {
      _log.warning('Failed to enqueue miniapp request from vibe_code: $e');
      ref
          .read(pendingProgramsNotifierProvider.notifier)
          .removeLocalPlaceholder(tempId);
      return 'ERROR';
    }
  }

  Future<String> discoverMiniApps() async {
    _log.info('Discovering mini apps');
    final programsRepo = ref.read(programsRepositoryProvider);
    return programsRepo.discoverMiniAppsJson();
  }

  Future<String> runMiniApp(String raw) async {
    _log.info('Running mini app: ${raw.replaceAll("\n", " ")}');

    String appName = '';
    String appId = '';
    try {
      final payload = jsonDecode(raw) as Map<String, dynamic>;
      appName = (payload['app_name'] ?? '').toString().trim();
      appId = (payload['app_id'] ?? '').toString().trim();
    } catch (e) {
      _log.warning('run_mini_app: failed to parse payload: $e');
      return jsonEncode({'status': 'ERROR', 'message': 'Invalid payload: $e'});
    }

    if (appName.isEmpty && appId.isEmpty) {
      return jsonEncode({
        'status': 'ERROR',
        'message': 'app_name or app_id is required',
      });
    }

    // Every app the user owns, loaded on the MiniApps page or not.
    var programs = ref.read(allProgramEntriesProvider);
    var pick = resolveMiniApp(
      programs,
      name: appName,
      id: appId,
      nameOf: (p) => p.name,
      idOf: (p) => p.id,
    );
    if (pick.program == null && pick.idBelongsTo == null) {
      // An app made a moment ago may not be in the phone's list yet.
      _log.info('run_mini_app: "$appName" ($appId) not in list, refreshing');
      ref.invalidate(programsCatalogLoaderProvider);
      try {
        await ref.read(programsCatalogLoaderProvider.future);
      } catch (e) {
        _log.warning('run_mini_app: catalog refresh failed: $e');
      }
      programs = ref.read(allProgramEntriesProvider);
      pick = resolveMiniApp(
        programs,
        name: appName,
        id: appId,
        nameOf: (p) => p.name,
        idOf: (p) => p.id,
      );
    }

    final conflict = pick.idBelongsTo;
    if (conflict != null) {
      _log.warning(
        'run_mini_app: app_id $appId is "${conflict.name}", not "$appName"',
      );
      return jsonEncode({
        'status': 'ERROR',
        'message':
            'app_id "$appId" is the app "${conflict.name}", not "$appName". '
            'Ask the user which app they mean.',
        'available': [for (final p in programs) p.name],
      });
    }
    final match = pick.program;
    if (match == null) {
      _log.warning('run_mini_app: no program found matching "$appName"');
      return jsonEncode({
        'status': 'ERROR',
        'message': 'No program found with name "$appName"',
        'available': [for (final p in programs) p.name],
      });
    }
    if (match.name != appName) {
      _log.info('run_mini_app: "$appName" ($appId) matched "${match.name}"');
    }

    try {
      final preparer = ref.read(programRunPreparerProvider);
      final run = preparer.runFull(
        match.id,
        syncFromRemote: true,
        trigger: ProgramRunTrigger.voice,
      );
      unawaited(
        run
            .then((result) {
              if (result.isFailure) {
                _log.warning(
                  'run_mini_app: finished with error: ${result.reason}',
                );
              }
            })
            .catchError((Object e) {
              _log.severe('run_mini_app: background execution failed: $e');
            }),
      );
      final early = await _resultIfEndsBeforeRunning(run, match.id);
      return runMiniAppReply(early);
    } catch (e) {
      _log.severe('run_mini_app: failed to start execution: $e');
      return jsonEncode({'status': 'ERROR', 'message': 'Failed to start: $e'});
    }
  }

  /// How long `run_mini_app` waits before answering the agent. Covers the
  /// sync, checks and Bluetooth before the first step; stays well under the
  /// LiveKit RPC reply limit.
  static const _runMiniAppStartWait = Duration(seconds: 6);

  /// The result when [run] ends before its first step starts (a check,
  /// Bluetooth or another app running); null once steps are running or the
  /// wait is over. A normal run answers as soon as its steps start.
  Future<ProgramRunResult?> _resultIfEndsBeforeRunning(
    Future<ProgramRunResult> run,
    String programId,
  ) async {
    final started = Completer<ProgramRunResult?>();
    final sub = ref.listen<ProgramRunStatus?>(programRunStatusProvider, (
      _,
      next,
    ) {
      if (!started.isCompleted &&
          next != null &&
          next.programId == programId &&
          next.phase == ProgramRunPhase.running) {
        started.complete(null);
      }
    });
    try {
      return await Future.any<ProgramRunResult?>([
        run,
        started.future,
        Future<ProgramRunResult?>.delayed(_runMiniAppStartWait),
      ]);
    } finally {
      sub.close();
    }
  }
}

/// The `run_mini_app` reply to the agent. [early] is the run's result when it
/// ended before its steps started, or null while it is still running.
@visibleForTesting
String runMiniAppReply(ProgramRunResult? early) {
  if (early == null) {
    return jsonEncode({'status': 'mini-app running'});
  }
  if (early.ok) {
    return jsonEncode({'status': 'mini-app finished'});
  }
  if (early.kind == ProgramRunFailureKind.cancelled) {
    return jsonEncode({'status': 'stopped'});
  }
  return jsonEncode({
    'status': 'ERROR',
    'message': early.reason ?? 'The mini-app could not start.',
  });
}

/// Picks the app for `run_mini_app` from the agent's [id] and [name]. The id
/// decides when the name agrees with it (or no name was sent); with no id
/// match the name is matched as before ([matchMiniAppByName]). An id and a
/// name that point at different apps is never guessed: [idBelongsTo] is the
/// app the id really is, and [program] stays null so nothing runs.
({T? program, T? idBelongsTo}) resolveMiniApp<T>(
  Iterable<T> programs, {
  required String name,
  required String id,
  required String Function(T) nameOf,
  required String Function(T) idOf,
}) {
  final wantedId = id.trim();
  T? byId;
  if (wantedId.isNotEmpty) {
    for (final p in programs) {
      if (idOf(p) == wantedId) {
        byId = p;
        break;
      }
    }
  }
  if (byId != null) {
    final agrees =
        name.trim().isEmpty || matchMiniAppByName([byId], name, nameOf) != null;
    return agrees
        ? (program: byId, idBelongsTo: null)
        : (program: null, idBelongsTo: byId);
  }
  if (name.trim().isEmpty) {
    return (program: null, idBelongsTo: null);
  }
  return (
    program: matchMiniAppByName(programs, name, nameOf),
    idBelongsTo: null,
  );
}

/// Finds the mini-app the agent means. Speech-to-text and the LLM rarely
/// repeat a name exactly ("the tip calculator app" for "Tip Calculator"), so:
/// exact (case-insensitive) first, then the same words ignoring spaces,
/// punctuation and a leading "the" / trailing "app", then a single name whose
/// whole words appear in the ask (or the ask's in the name). Whole words only:
/// "Art" never matches "smart scanner". Two or more loose hits → null, so the
/// agent asks instead of running the wrong app.
T? matchMiniAppByName<T>(
  Iterable<T> programs,
  String appName,
  String Function(T) nameOf,
) {
  final ask = appName.trim().toLowerCase();
  if (ask.isEmpty) {
    return null;
  }
  for (final p in programs) {
    if (nameOf(p).trim().toLowerCase() == ask) {
      return p;
    }
  }
  final askWords = _miniAppNameWords(ask);
  if (askWords.isEmpty) {
    return null;
  }
  final askKey = askWords.join();
  final same = programs
      .where((p) => _miniAppNameWords(nameOf(p)).join() == askKey)
      .toList();
  if (same.length == 1) {
    return same.single;
  }
  if (same.length > 1) {
    return null;
  }
  final loose = programs.where((p) {
    final name = _miniAppNameWords(nameOf(p));
    return name.isNotEmpty &&
        (_containsWords(askWords, name) || _containsWords(name, askWords));
  }).toList();
  return loose.length == 1 ? loose.single : null;
}

/// [part] appears in [whole] as consecutive whole words.
bool _containsWords(List<String> whole, List<String> part) {
  if (part.isEmpty || part.length > whole.length) {
    return false;
  }
  for (var i = 0; i + part.length <= whole.length; i++) {
    var all = true;
    for (var j = 0; j < part.length; j++) {
      if (whole[i + j] != part[j]) {
        all = false;
        break;
      }
    }
    if (all) {
      return true;
    }
  }
  return false;
}

List<String> _miniAppNameWords(String name) {
  var words = name
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length > 1 && words.first == 'the') {
    words = words.sublist(1);
  }
  while (words.length > 1 &&
      (words.last == 'app' ||
          words.last == 'mini' ||
          words.last == 'miniapp')) {
    words = words.sublist(0, words.length - 1);
  }
  return words;
}
