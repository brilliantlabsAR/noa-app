import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/providers/program_provider.dart';

/// One app in the light list of everything the user owns.
class ProgramIndexEntry {
  const ProgramIndexEntry({
    required this.id,
    required this.name,
    required this.description,
  });

  final String id;
  final String name;
  final String description;

  /// From a `GET /api/programs/index/` row (or any program row).
  static ProgramIndexEntry? fromMap(Map<String, dynamic> row) {
    final id = (row['id'] ?? '').toString();
    if (id.isEmpty) {
      return null;
    }
    return ProgramIndexEntry(
      id: id,
      name: (row['name'] ?? '').toString(),
      description: (row['description'] ?? '').toString(),
    );
  }

  Map<String, String> toJson() => {
    'id': id,
    'name': name,
    'description': description,
  };
}

/// Every app the user owns, by id, from the server's index. The MiniApps
/// page loads full rows a page at a time; this list stays whole, so voice
/// ("run Sign Reader") and name checks see apps that are not loaded yet.
class ProgramIndexNotifier extends Notifier<Map<String, ProgramIndexEntry>> {
  @override
  Map<String, ProgramIndexEntry> build() => const {};

  void replace(Iterable<ProgramIndexEntry> entries) {
    state = {for (final e in entries) e.id: e};
  }

  void remove(String id) {
    if (!state.containsKey(id)) {
      return;
    }
    state = Map.of(state)..remove(id);
  }
}

final programIndexProvider =
    NotifierProvider<ProgramIndexNotifier, Map<String, ProgramIndexEntry>>(
      ProgramIndexNotifier.new,
    );

/// All of the user's apps for voice and name checks: the index, with any
/// loaded app taking its place (so a rename or a just-made app shows at once).
final allProgramEntriesProvider = Provider<List<ProgramIndexEntry>>((ref) {
  final index = ref.watch(programIndexProvider);
  final loaded = ref.watch(
    programsNotifierProvider.select((s) => s.programsById),
  );
  return [
    for (final e in index.values)
      if (!loaded.containsKey(e.id)) e,
    for (final p in loaded.values)
      ProgramIndexEntry(id: p.id, name: p.name, description: p.description),
  ];
});

/// [entries] as the `programs` JSON Noa's agent reads.
String programEntriesJson(List<ProgramIndexEntry> entries) =>
    jsonEncode([for (final e in entries) e.toJson()]);
