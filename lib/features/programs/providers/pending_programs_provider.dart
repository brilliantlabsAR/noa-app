import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/notifications/program_request_fcm_handler.dart';
import 'package:noa/features/programs/utils/miniapp_job_payload.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pending_programs_provider.g.dart';

final _log = Logger('PendingProgramsProvider');

// ─────────────────────────────────────────────────────────────────────────────
// Data model
// ─────────────────────────────────────────────────────────────────────────────

/// Data class for a pending (in-flight) miniapp creation request.
class PendingProgramRequest {
  final String id;
  final String programId;
  final String status;
  final String payload;
  final String? error;
  final DateTime createdAt;

  /// True when this is an optimistic local placeholder not yet confirmed in DB.
  final bool isLocal;

  const PendingProgramRequest({
    required this.id,
    required this.programId,
    required this.status,
    required this.payload,
    this.error,
    required this.createdAt,
    this.isLocal = false,
  });

  bool get isPending => status == 'queued' || status == 'pending';

  /// A server card older than this never got its push: the worker gives a
  /// job three 15-minute leases, then fails it. Hidden on hydrate.
  static const Duration staleAfter = Duration(hours: 2);

  bool get isStale => DateTime.now().difference(createdAt) > staleAfter;

  bool get isDone => status == 'completed';

  bool get isError => status == 'failed';

  PendingProgramRequest copyWith({String? status, String? error}) {
    return PendingProgramRequest(
      id: id,
      programId: programId,
      status: status ?? this.status,
      error: error ?? this.error,
      payload: payload,
      createdAt: createdAt,
      isLocal: isLocal,
    );
  }

  factory PendingProgramRequest.fromApiMap(Map<String, dynamic> data) {
    final id = (data['id'] ?? '').toString();
    final rawPayload = data['payload'];
    // Row `program_id` / `created_at` come from the server row; older rows
    // only carry the payload's programId and no time.
    final rowProgramId = (data['program_id'] ?? '').toString().trim();
    return PendingProgramRequest(
      id: id,
      programId: rowProgramId.isNotEmpty
          ? rowProgramId
          : MiniappJobPayload.programId(rawPayload),
      status: (data['status'] ?? 'pending').toString(),
      payload: MiniappJobPayload.description(rawPayload),
      error: data['error']?.toString(),
      createdAt:
          DateTime.tryParse((data['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  factory PendingProgramRequest.fromCreateResult(MiniappJobResult result) {
    return PendingProgramRequest(
      id: result.id.toString(),
      programId: result.programId,
      status: result.status,
      payload: result.descriptionText,
      error: result.error,
      createdAt: result.createdAt ?? DateTime.now(),
    );
  }

  factory PendingProgramRequest.fromFcm({
    required String jobRequestId,
    required String status,
    String programId = '',
    String payload = '',
    String? error,
  }) {
    return PendingProgramRequest(
      id: jobRequestId,
      programId: programId,
      status: status,
      payload: payload,
      error: error,
      createdAt: DateTime.now(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Notifier
// ─────────────────────────────────────────────────────────────────────────────

/// Holds the list of pending program creation requests for the current user.
@Riverpod(keepAlive: true)
class PendingProgramsNotifier extends _$PendingProgramsNotifier {
  @override
  List<PendingProgramRequest> build() => [];

  void addLocalPlaceholder(String tempId, String description) {
    final lowerDesc = description.trim().toLowerCase();
    if (state.any(
      (r) => r.id == tempId || r.payload.trim().toLowerCase() == lowerDesc,
    )) {
      _log.info(
        'Skipping local placeholder for duplicate ID or payload: $tempId',
      );
      return;
    }
    final req = PendingProgramRequest(
      id: tempId,
      programId: '',
      status: 'pending',
      payload: description,
      createdAt: DateTime.now(),
      isLocal: true,
    );
    state = [req, ...state];
    _log.info('Added local placeholder: $tempId');
  }

  void removeLocalPlaceholder(String tempId) {
    state = state.where((r) => r.id != tempId).toList();
    _log.info('Removed local placeholder: $tempId');
  }

  /// Replace local placeholder with the server-backed request after POST.
  void confirmCreateRequest({
    required String tempId,
    required MiniappJobResult result,
  }) {
    removeLocalPlaceholder(tempId);
    upsert(PendingProgramRequest.fromCreateResult(result));
    _log.info(
      'Miniapp request queued: id=${result.id} status=${result.status} '
      '(awaiting FCM)',
    );
  }

  void upsert(PendingProgramRequest req) {
    final idx = state.indexWhere((r) => r.id == req.id);
    if (idx >= 0) {
      state = [...state.sublist(0, idx), req, ...state.sublist(idx + 1)];
    } else {
      final isTerminal = req.isDone || req.isError;
      final withoutLocal = state.where((r) {
        if (!r.isLocal) {
          return true;
        }
        if (isTerminal) {
          return false;
        }
        return !(req.programId.isNotEmpty && r.programId == req.programId);
      }).toList();
      state = [...withoutLocal, req];
    }
  }

  void remove(String id) {
    state = state.where((r) => r.id != id).toList();
  }

  void markDoneByProgramId(String programId) {
    final matches = state
        .where((r) => r.programId == programId)
        .map((r) => r.id)
        .toList();
    if (matches.isEmpty) {
      return;
    }

    for (final id in matches) {
      final idx = state.indexWhere((r) => r.id == id);
      if (idx >= 0) {
        state = [
          ...state.sublist(0, idx),
          state[idx].copyWith(status: 'completed'),
          ...state.sublist(idx + 1),
        ];
      }
    }
    Future.delayed(const Duration(seconds: 4), () {
      for (final id in matches) {
        remove(id);
      }
    });
    _log.info(
      'Marked ${matches.length} pending card(s) completed for program $programId',
    );
  }

  /// App back in foreground: apply build pushes cached by the background
  /// isolate, then re-check the server only if a server card still says
  /// "Building…" (its push may have been lost). No-op otherwise.
  Future<void> reconcileOnResume() async {
    await flushPendingProgramFcmCache(ref);
    if (!state.any((r) => !r.isLocal && r.isPending)) {
      return;
    }
    await hydratePendingProgramRequestsOnce(ref);
  }

  /// Cold-start reconcile only — not used for polling.
  Future<void> loadFromApi(ProgramsRepository repository, String userId) async {
    try {
      final rows = await repository.listMiniappRequests();

      final pendingRemote = <PendingProgramRequest>[];
      final doneProgramIds = <String>{};

      for (final data in rows) {
        // The list is the caller's own rows (login required) and may not
        // carry userId; only skip a row that names another user.
        final rowUser = (data['userId'] ?? '').toString();
        if (rowUser.isNotEmpty && rowUser != userId) {
          continue;
        }
        try {
          final req = PendingProgramRequest.fromApiMap(data);
          if (req.isPending && req.isStale) {
            _log.info(
              'Dropping stale Building card id=${req.id} '
              'created=${req.createdAt.toIso8601String()}',
            );
          } else if (req.isPending) {
            pendingRemote.add(req);
          } else if ((req.isDone || req.isError) && req.programId.isNotEmpty) {
            doneProgramIds.add(req.programId);
          }
        } catch (e) {
          _log.warning('Skipping malformed miniapp request row: $e');
        }
      }

      final filteredLocal = state.where((local) {
        if (!local.isLocal) {
          return false;
        }
        if (local.programId.isNotEmpty &&
            doneProgramIds.contains(local.programId)) {
          return false;
        }
        final hasRemoteMatch = pendingRemote.any(
          (remote) =>
              remote.programId.isNotEmpty &&
              local.programId == remote.programId,
        );
        return !hasRemoteMatch;
      }).toList();

      state = [...filteredLocal, ...pendingRemote];
      _log.info(
        'Hydrated program requests: ${pendingRemote.length} pending, '
        '${filteredLocal.length} local kept',
      );
    } catch (e) {
      _log.warning('Failed to hydrate program requests: $e');
    }
  }
}

/// Keeps pending-request state alive while logged in. Updates come from FCM.
@Riverpod(keepAlive: true)
void pendingProgramsBridge(Ref ref) {
  final isLoggedIn = ref.watch(
    appStateManagerProvider.select((s) => s.isLoggedIn),
  );
  if (!isLoggedIn) {
    return;
  }

  Future.microtask(() async {
    await flushPendingProgramFcmCache(ref);
    await hydratePendingProgramRequestsOnce(ref);
  });
}
