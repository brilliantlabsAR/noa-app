import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';

final _log = Logger('PublishedPrograms');

/// Published community programs from `GET /api/programs/?published=true`.
///
/// Keeps the previous list visible while [refreshInBackground] runs so the
/// Store tab does not flash empty on tab switches.
final publishedProgramsCatalogProvider =
    AsyncNotifierProvider<PublishedProgramsCatalog, List<Program>>(
      PublishedProgramsCatalog.new,
    );

class PublishedProgramsCatalog extends AsyncNotifier<List<Program>> {
  @override
  Future<List<Program>> build() async {
    return _fetchPublished(ref);
  }

  /// Optimistically / sync like state for a store listing.
  void patchLike({
    required String programId,
    required bool isLiked,
    required int likeCount,
  }) {
    final current = state.asData?.value;
    if (current == null) {
      return;
    }
    state = AsyncData([
      for (final program in current)
        if (program.id == programId)
          program.copyWith(isLiked: isLiked, likeCount: likeCount)
        else
          program,
    ]);
  }

  /// A listing this player reported leaves their store at once (the server
  /// also leaves it out of their next fetch).
  void removeProgram(String programId) {
    final current = state.asData?.value;
    if (current == null || !current.any((p) => p.id == programId)) {
      return;
    }
    state = AsyncData([
      for (final program in current)
        if (program.id != programId) program,
    ]);
  }

  /// Refreshes store data without clearing the grid (stale-while-revalidate).
  Future<void> refreshInBackground() async {
    switch (state) {
      case AsyncData(:final value):
        state = AsyncData(value);
      default:
        break;
    }
    state = await AsyncValue.guard(() => _fetchPublished(ref));
  }
}

Future<List<Program>> _fetchPublished(Ref ref) async {
  final programsRepo = ref.read(programsRepositoryProvider);
  final rawList = await programsRepo.listPublishedPrograms();

  _log.info('Fetched ${rawList.length} published programs');

  final list = <Program>[];
  for (final data in rawList) {
    try {
      final id = (data['id'] ?? '').toString();
      if (id.isEmpty) {
        continue;
      }
      list.add(parseProgramFromMap(data, id, forListing: true));
    } catch (e) {
      _log.warning('Skipping malformed published program: $e');
    }
  }
  return list;
}
