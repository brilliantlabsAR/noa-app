import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';

final _log = Logger('PublishedPrograms');

/// Published community programs from `GET /api/programs/?published=true`,
/// loaded a page at a time ([loadMore]) and searched on the server
/// ([setSearch]).
///
/// Keeps the previous list visible while [refreshInBackground] runs so the
/// Store tab does not flash empty on tab switches.
final publishedProgramsCatalogProvider =
    AsyncNotifierProvider<PublishedProgramsCatalog, List<Program>>(
      PublishedProgramsCatalog.new,
    );

/// Whether the store has more pages, and whether one is loading.
typedef StorePaging = ({bool hasMore, bool loadingMore});

final storePagingProvider = NotifierProvider<StorePagingNotifier, StorePaging>(
  StorePagingNotifier.new,
);

class StorePagingNotifier extends Notifier<StorePaging> {
  @override
  StorePaging build() => (hasMore: false, loadingMore: false);

  void set({required bool hasMore, required bool loadingMore}) {
    state = (hasMore: hasMore, loadingMore: loadingMore);
  }
}

class PublishedProgramsCatalog extends AsyncNotifier<List<Program>> {
  String _search = '';
  int _loadedPages = 0;
  bool _hasMore = false;
  bool _loadingMore = false;

  /// Bumped on every reset, so a page that lands after a new search or a
  /// refresh is dropped instead of mixed in.
  int _generation = 0;

  @override
  Future<List<Program>> build() async {
    return _firstPage();
  }

  String get search => _search;

  /// Searches the whole store on the server; an empty [query] lists it all.
  Future<void> setSearch(String query) async {
    final next = query.trim();
    if (next == _search) {
      return;
    }
    _search = next;
    // The current cards stay until the results land: no skeleton flash per
    // keystroke.
    state = await AsyncValue.guard(_firstPage);
  }

  /// Appends the next page, if there is one and none is loading.
  Future<void> loadMore() async {
    final current = state.asData?.value;
    if (current == null || !_hasMore || _loadingMore) {
      return;
    }
    final generation = _generation;
    _setPaging(loadingMore: true);
    try {
      final page = await _fetchPage(
        ref,
        page: _loadedPages + 1,
        search: _search,
      );
      if (generation != _generation) {
        return;
      }
      _loadedPages++;
      _hasMore = page.hasMore;
      final known = {for (final p in current) p.id};
      state = AsyncData([
        ...current,
        for (final p in page.programs)
          if (!known.contains(p.id)) p,
      ]);
    } catch (e) {
      _log.warning('Store page ${_loadedPages + 1} failed: $e');
    } finally {
      if (generation == _generation) {
        _setPaging(loadingMore: false);
      }
    }
  }

  Future<List<Program>> _firstPage() async {
    final generation = ++_generation;
    _loadingMore = false;
    final page = await _fetchPage(ref, page: 1, search: _search);
    if (generation == _generation) {
      _loadedPages = 1;
      _hasMore = page.hasMore;
      _setPaging(loadingMore: false);
    }
    return page.programs;
  }

  void _setPaging({required bool loadingMore}) {
    _loadingMore = loadingMore;
    ref
        .read(storePagingProvider.notifier)
        .set(hasMore: _hasMore, loadingMore: loadingMore);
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
    state = await AsyncValue.guard(_firstPage);
  }
}

Future<({List<Program> programs, bool hasMore})> _fetchPage(
  Ref ref, {
  required int page,
  required String search,
}) async {
  final result = await ref
      .read(programsRepositoryProvider)
      .listPublishedProgramsPage(page: page, search: search);

  final list = <Program>[];
  for (final data in result.items) {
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
  return (programs: list, hasMore: result.hasMore);
}
