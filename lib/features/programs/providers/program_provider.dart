import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_index_provider.dart';
import 'package:noa/features/programs/services/program_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'program_provider.freezed.dart';
part 'program_provider.g.dart';

final _log = Logger('ProgramProvider');

@freezed
sealed class ProgramsState with _$ProgramsState {
  const factory ProgramsState({
    @Default(<String, Program>{}) Map<String, Program> programsById,
    @Default(TriggerMapping()) TriggerMapping mapping,
    @Default(<VoiceCommand>[]) List<VoiceCommand> voiceCommands,
    @Default(false) bool isLoading,
    String? lastError,
  }) = _ProgramsState;

  const ProgramsState._();

  // Computed property to replace programs list
  List<Program> get programs => programsById.values.toList();

  // Computed property for sorted programs
  List<Program> get programsSorted {
    final list = programs;
    list.sort((a, b) {
      // Active programs first
      if (a.active != b.active) return a.active ? -1 : 1;
      // Then by updatedAt descending
      final at = a.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cmp = bt.compareTo(at);
      if (cmp != 0) return cmp;
      // Tie-breaker: id descending (newer IDs first)
      final idCmp = b.id.compareTo(a.id);
      if (idCmp != 0) return idCmp;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  // Direct access to trigger mapping
  TriggerMapping get triggerMapping => mapping;
}

@riverpod
class ProgramsNotifier extends _$ProgramsNotifier {
  ProgramStorage? _storage;

  @override
  ProgramsState build() {
    _storage ??= ProgramStorage();

    const mapping = TriggerMapping(
      doubleTapProgramId: null, // default handled by system (Noa/LiveKit)
      longPressProgramId: null,
      holdProgramId: null,
      patternMaxIntervalMs: 400,
      patterns: <PatternBinding>[],
    );

    // Local bootstrap for store upgrades; API catalog replaces via session host.
    Future.microtask(loadFromDisk);
    return const ProgramsState(
      programsById: {},
      mapping: mapping,
      isLoading: true,
    );
  }

  Future<void> loadFromDisk() async {
    try {
      final loadedMapping = await _storage!.loadMapping();
      final loadedVoices = await _storage!.loadVoice();
      // Read-only bootstrap from legacy programs.json (v1→v2 migration inside).
      // Catalog is not written back to disk — API is source of truth after sync.
      final diskPrograms = await _storage!.loadPrograms();
      if (!ref.mounted) {
        return;
      }
      final byId = <String, Program>{for (final p in diskPrograms) p.id: p};
      state = state.copyWith(
        programsById: byId,
        mapping: loadedMapping,
        voiceCommands: loadedVoices,
        isLoading: false,
        lastError: null,
      );
    } catch (e) {
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(isLoading: false, lastError: e.toString());
      _log.warning('Failed to load programs state from disk: $e');
    }
  }

  void addProgram(Program program) {
    final nextMap = Map<String, Program>.from(state.programsById)
      ..[program.id] = program;
    state = state.copyWith(programsById: nextMap);
  }

  String getProgramsAsJson() {
    try {
      final list = state.programsById.values
          .map(
            (p) => {'id': p.id, 'name': p.name, 'description': p.description},
          )
          .toList();
      return jsonEncode(list);
    } catch (e) {
      _log.warning('Failed to encode programs JSON: $e');
      return '[]';
    }
  }

  void updateProgram(Program program) {
    final nextMap = Map<String, Program>.from(state.programsById)
      ..[program.id] = program;
    state = state.copyWith(programsById: nextMap);
  }

  // Adopt a newly created remote id by replacing the local temporary id.
  // Useful when creating with API ID.unique() and receiving $id post-create.
  void adoptProgramId({required String oldId, required String newId}) {
    if (oldId == newId || oldId.isEmpty || newId.isEmpty) return;
    if (!state.programsById.containsKey(oldId)) return;
    final nextMap = Map<String, Program>.from(state.programsById);
    final old = nextMap.remove(oldId)!;
    nextMap[newId] = old.copyWith(id: newId);
    state = state.copyWith(programsById: nextMap);
  }

  void removeProgram(String programId) {
    ref.read(programIndexProvider.notifier).remove(programId);
    if (!state.programsById.containsKey(programId)) return;
    final nextMap = Map<String, Program>.from(state.programsById)
      ..remove(programId);
    state = state.copyWith(programsById: nextMap);
  }

  /// Adds or refreshes [rows] (a page of the user's apps). Apps already
  /// loaded stay, so an app open in the editor never vanishes; with
  /// [existingIds] (the whole index), apps deleted on the server leave.
  void mergeProgramsFromRemote(List<Program> rows, {Set<String>? existingIds}) {
    final nextMap = Map<String, Program>.from(state.programsById);
    if (existingIds != null) {
      nextMap.removeWhere((id, _) => !existingIds.contains(id));
    }
    for (final p in rows) {
      nextMap[p.id] = p;
    }
    state = state.copyWith(
      programsById: nextMap,
      lastError: null,
      isLoading: false,
    );
  }

  void setProgramsFromRemote(List<Program> remote) {
    final nextMap = <String, Program>{for (final p in remote) p.id: p};
    state = state.copyWith(
      programsById: nextMap,
      lastError: null,
      isLoading: false,
    );
  }

  // Upsert a program from realtime payload (programs collection)
  void upsertProgramFromRemote(Map<String, dynamic> doc) {
    final id = (doc['\$id'] ?? doc['id'] ?? '').toString();
    if (id.isEmpty) return;
    final name = (doc['name'] ?? '').toString();
    if (name.isEmpty) return;
    final description = (doc['description'] as String?)?.toString() ?? '';
    final icon = (doc['icon'] as String?)?.toString() ?? '✨';
    // Robust color parsing from various shapes (num, decimal string, hex string)
    int parseColor(dynamic v) {
      try {
        if (v is num) return v.toInt();
        if (v is String) {
          final s = v.trim();
          if (s.startsWith('0x')) return int.parse(s);
          if (s.startsWith('#')) return int.parse('0xFF${s.substring(1)}');
          return int.parse(s);
        }
      } catch (_) {}
      return 0xFF4eaef9;
    }

    final color = parseColor(doc['color']);
    final favorite = (doc['favorite'] is bool)
        ? doc['favorite'] as bool
        : false;
    final active = (doc['active'] is bool) ? doc['active'] as bool : true;
    final version = (doc['version'] as String?)?.toString() ?? '1.0.0';

    // Do NOT mutate flnodesProject from realtime. Preserve existing project
    // in state; the Program Editor owns project load/save.
    final existing = state.programsById[id];
    final Map<String, dynamic> flnodesProject =
        existing?.flnodesProject ?? const <String, dynamic>{};

    // Parse API system timestamps ($updatedAt, $createdAt)
    DateTime? parseTs(dynamic v) {
      if (v is String && v.isNotEmpty) {
        try {
          return DateTime.parse(v);
        } catch (_) {}
      }
      return null;
    }

    final updatedAt = parseTs(doc['\$updatedAt']) ?? existing?.updatedAt;
    final createdAt = parseTs(doc['\$createdAt']) ?? existing?.createdAt;

    final program = Program(
      id: id,
      name: name,
      description: description,
      icon: icon,
      color: color,
      favorite: favorite,
      active: active,
      version: version,
      flnodesProject: flnodesProject,
      updatedAt: updatedAt,
      createdAt: createdAt,
    );
    final nextMap = Map<String, Program>.from(state.programsById)
      ..[id] = program;
    state = state.copyWith(programsById: nextMap);
  }

  void removeProgramFromRemote(String id) {
    ref.read(programIndexProvider.notifier).remove(id);
    if (!state.programsById.containsKey(id)) return;
    final nextMap = Map<String, Program>.from(state.programsById)..remove(id);
    state = state.copyWith(programsById: nextMap);
  }

  // --- API realtime merge helpers (MVP) ---

  // (Removed) realtime node/connection upserts and removals. Graph mutations
  // are owned by the Program Editor only.

  void setActive(String programId, bool active) {
    final existing = state.programsById[programId];
    if (existing == null) return;
    final nextMap = Map<String, Program>.from(state.programsById)
      ..[programId] = existing.copyWith(active: active);
    state = state.copyWith(programsById: nextMap);
  }

  // Awake-only mapping updates
  void setDoubleTap(String? programId) {
    state = state.copyWith(
      mapping: state.mapping.copyWith(doubleTapProgramId: programId),
    );
    _persistMapping();
  }

  void setLongPress(String? programId) {
    state = state.copyWith(
      mapping: state.mapping.copyWith(longPressProgramId: programId),
    );
    _persistMapping();
  }

  void setHold(String? programId) {
    state = state.copyWith(
      mapping: state.mapping.copyWith(holdProgramId: programId),
    );
    _persistMapping();
  }

  void resetBindingsToDefaults() {
    // Awake.doubleTap defaults to Noa/LiveKit (external); we keep null here to denote system default
    state = state.copyWith(mapping: const TriggerMapping());
    _persistMapping();
  }

  void updateMapping(TriggerMapping mapping) {
    state = state.copyWith(mapping: mapping);
    _persistMapping();
  }

  /// Check if a program with the same name already exists in the library.
  bool isNameDuplicate(String name, {String? excludeId}) {
    final lowerName = name.trim().toLowerCase();
    bool same(String id, String other) =>
        (excludeId == null || id != excludeId) &&
        other.trim().toLowerCase() == lowerName;
    // Apps not loaded yet are in the index; a loaded app's own name wins
    // over its index entry (which may predate a rename).
    return state.programsById.values.any((p) => same(p.id, p.name)) ||
        ref
            .read(programIndexProvider)
            .values
            .any(
              (e) =>
                  !state.programsById.containsKey(e.id) && same(e.id, e.name),
            );
  }

  Future<void> _persistMapping() async {
    if (!ref.mounted) return;
    final mappingSnapshot = state.mapping;
    try {
      await _storage?.saveMapping(mappingSnapshot);
    } catch (_) {}
  }
}

// Computed providers for UI
final programsSortedProvider = Provider<List<Program>>((ref) {
  return ref.watch(programsNotifierProvider).programsSorted;
});

final programByIdProvider = Provider.family<Program?, String>(
  (ref, id) => ref.watch(programsNotifierProvider).programsById[id],
);
