import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_index_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';
import 'package:noa/features/programs/utils/program_version_history.dart';

final _log = Logger('ProgramsCatalogLoader');

/// Loads the user's programs from the API into [programsNotifierProvider].
///
/// Only started from [programsSessionHost] while [AppStateManager.userId] is set.
/// [ApiClient] attaches the session token; no separate JWT check here.
final programsCatalogLoaderProvider = FutureProvider<void>((ref) async {
  await _syncProgramsCatalog(ref);
});

final programsCatalogSearchProvider = FutureProvider.autoDispose
    .family<void, String>((ref, query) async {
      await _syncProgramsCatalog(ref, query: query);
    });

Future<void> _syncProgramsCatalog(Ref ref, {String query = ''}) async {
  try {
    final repo = ref.read(programsRepositoryProvider);
    final index = await repo.listProgramIndex();
    if (index != null) {
      // Light list of everything for voice and name checks; full rows only
      // for the first page. More pages load as the MiniApps page scrolls.
      final page = await repo.listProgramsPage(page: 1);
      if (!ref.mounted) {
        return;
      }
      final entries = [
        for (final row in index) ?ProgramIndexEntry.fromMap(row),
      ];
      ref.read(programIndexProvider.notifier).replace(entries);
      ref
          .read(programsNotifierProvider.notifier)
          .mergeProgramsFromRemote(
            _parseRows(page.items),
            existingIds: {for (final e in entries) e.id},
          );
      ref.read(ownProgramsPagerProvider.notifier).reset(hasMore: page.hasMore);
      _log.info(
        'Programs catalog: index ${entries.length}, '
        'page 1 ${page.items.length}${page.hasMore ? ' (more)' : ''}',
      );
      return;
    }

    // A server without the index: the whole list, as before.
    final allPrograms = await _fetchPrograms(ref);
    final term = query.trim().toLowerCase();
    final list = term.isEmpty
        ? allPrograms
        : allPrograms
              .where((p) => p.name.toLowerCase().contains(term))
              .toList();

    if (!ref.mounted) {
      return;
    }
    ref.read(programsNotifierProvider.notifier).setProgramsFromRemote(list);
    ref.read(programIndexProvider.notifier).replace([
      for (final p in allPrograms)
        ProgramIndexEntry(id: p.id, name: p.name, description: p.description),
    ]);
    ref.read(ownProgramsPagerProvider.notifier).reset(hasMore: false);
    _log.info(
      'Programs catalog: ${list.length} item(s)'
      '${term.isEmpty ? '' : ' (search="$term")'}',
    );
  } catch (e, st) {
    // Signed out mid-refresh (logout clears the token first): expected, not
    // a fault — SEVERE would file it as an error report.
    if (e is ApiException && e.statusCode == 401) {
      _log.info('Programs catalog sync skipped — not signed in');
    } else {
      _log.severe('Programs catalog sync failed: $e', e, st);
    }
    rethrow;
  }
}

Future<List<Program>> _fetchPrograms(Ref ref) async {
  final rawList = await ref.read(programsRepositoryProvider).listPrograms();
  return _parseRows(rawList);
}

/// Whether the MiniApps page has more of the user's apps to load.
typedef OwnProgramsPaging = ({bool hasMore, bool loadingMore});

/// Loads the user's apps past the first page as the MiniApps page scrolls.
class OwnProgramsPager extends Notifier<OwnProgramsPaging> {
  int _loadedPages = 0;

  @override
  OwnProgramsPaging build() => (hasMore: false, loadingMore: false);

  /// After a fresh first page.
  void reset({required bool hasMore}) {
    _loadedPages = 1;
    state = (hasMore: hasMore, loadingMore: false);
  }

  Future<void> loadMore() async {
    if (!state.hasMore || state.loadingMore) {
      return;
    }
    state = (hasMore: true, loadingMore: true);
    final pageNumber = _loadedPages + 1;
    try {
      final page = await ref
          .read(programsRepositoryProvider)
          .listProgramsPage(page: pageNumber);
      if (!ref.mounted) {
        return;
      }
      ref
          .read(programsNotifierProvider.notifier)
          .mergeProgramsFromRemote(_parseRows(page.items));
      _loadedPages = pageNumber;
      state = (hasMore: page.hasMore, loadingMore: false);
    } catch (e) {
      _log.warning('Own apps page $pageNumber failed: $e');
      if (ref.mounted) {
        state = (hasMore: true, loadingMore: false);
      }
    }
  }
}

final ownProgramsPagerProvider =
    NotifierProvider<OwnProgramsPager, OwnProgramsPaging>(OwnProgramsPager.new);

/// The user's apps matching [query], searched on the server across every
/// page. Kept apart from [programsNotifierProvider] so a search never
/// replaces the shared list.
final ownProgramsSearchProvider = FutureProvider.autoDispose
    .family<List<Program>, String>((ref, query) async {
      final page = await ref
          .read(programsRepositoryProvider)
          .listProgramsPage(page: 1, search: query);
      return _parseRows(page.items);
    });

/// One of the user's apps that is not loaded yet (a link or notification
/// opened it): fetched by id and added to [programsNotifierProvider].
final programFetchByIdProvider = FutureProvider.autoDispose
    .family<Program?, String>((ref, id) async {
      final data = await ref.read(programsRepositoryProvider).getProgram(id);
      final programId = (data['id'] ?? id).toString();
      final program = _parseProgramFromMap(data, programId, forListing: true);
      if (ref.mounted) {
        ref.read(programsNotifierProvider.notifier).mergeProgramsFromRemote([
          program,
        ]);
      }
      return program;
    });

List<Program> _parseRows(List<Map<String, dynamic>> rawList) {
  final list = <Program>[];
  for (final data in rawList) {
    try {
      list.add(
        _parseProgramFromMap(
          data,
          data['id']?.toString() ?? '',
          forListing: true,
        ),
      );
    } catch (e) {
      _log.warning('Skipping malformed program id=${data['id']}: $e');
    }
  }
  return list;
}

/// Keeps only fork/author metadata from a full flnodes project graph.
///
/// List endpoints return entire graphs (often with embedded media). Holding
/// those in RAM for every store/library row can exceed the iOS process limit.
Map<String, dynamic> slimFlnodesProjectForListing(Map<String, dynamic> full) {
  const keys = {
    '_forkedFromId',
    '_forkedFromVersion',
    'originalAuthorId',
    'originalAuthorName',
    'ownerName',
    'userId',
  };
  final slim = <String, dynamic>{};
  for (final k in keys) {
    final v = full[k];
    if (v != null) {
      slim[k] = v;
    }
  }
  return slim;
}

/// Parses a [Program] from an API program JSON map.
Program parseProgramFromMap(
  Map<String, dynamic> data,
  String id, {
  String? updatedAt,
  String? createdAt,
  bool forListing = false,
}) {
  return _parseProgramFromMap(
    data,
    id,
    updatedAt: updatedAt,
    createdAt: createdAt,
    forListing: forListing,
  );
}

Program _parseProgramFromMap(
  Map<String, dynamic> data,
  String id, {
  String? updatedAt,
  String? createdAt,
  bool forListing = false,
}) {
  int parseColor(dynamic v) {
    try {
      if (v is num) {
        return v.toInt();
      }
      if (v is String && v.isNotEmpty) {
        final s = v.trim();
        if (s.startsWith('0x') || s.startsWith('0X')) {
          return int.parse(s);
        }
        if (s.startsWith('#')) {
          return int.parse('0xFF${s.substring(1)}');
        }
        return int.parse(s);
      }
    } catch (_) {}
    return 0xFF4eaef9;
  }

  DateTime? parseTs(String? v) {
    if (v != null && v.isNotEmpty) {
      try {
        return DateTime.parse(v);
      } catch (_) {}
    }
    return null;
  }

  Map<String, dynamic> flnodesProject = {};
  final projStr = data['flnodesProject']?.toString();
  if (projStr != null && projStr.isNotEmpty) {
    try {
      final decoded = jsonDecode(projStr) as Map<String, dynamic>;
      flnodesProject = forListing
          ? slimFlnodesProjectForListing(decoded)
          : decoded;
    } catch (_) {}
  }

  final iconRaw = data['icon']?.toString();
  final icon = iconRaw ?? '';

  final forkedFromId =
      data['forkedFromId']?.toString() ??
      flnodesProject['_forkedFromId']?.toString();
  final forkedFromVersion =
      data['forkedFromVersion']?.toString() ??
      flnodesProject['_forkedFromVersion']?.toString();

  final authorAvatarIdRaw = data['authorAvatarId'];
  final authorAvatarIdTrimmed = authorAvatarIdRaw?.toString().trim();
  final authorAvatarId =
      (authorAvatarIdTrimmed != null && authorAvatarIdTrimmed.isNotEmpty)
      ? authorAvatarIdTrimmed
      : null;
  final authorAvatarVersionRaw = data['authorAvatarVersion'];
  final int? authorAvatarVersion;
  if (authorAvatarVersionRaw is num) {
    authorAvatarVersion = authorAvatarVersionRaw.toInt();
  } else if (authorAvatarVersionRaw != null) {
    authorAvatarVersion = int.tryParse(authorAvatarVersionRaw.toString());
  } else {
    authorAvatarVersion = null;
  }

  return Program(
    id: id,
    name: (data['name'] ?? '').toString(),
    description: (data['description'] ?? '').toString(),
    icon: icon,
    color: parseColor(data['color']),
    authorName: (data['authorName'] ?? '').toString(),
    authorAvatar: (data['authorAvatar'] ?? '').toString(),
    authorAvatarId: authorAvatarId,
    authorAvatarVersion: authorAvatarVersion,
    authorAvatarCacheKey: _optionalText(data['authorAvatarCacheKey']),
    authorGenesisState: (data['authorGenesisState'] ?? '').toString(),
    authorGenesisOnboardingStep:
        (data['authorGenesisOnboardingStep'] as num?)?.toInt() ?? 0,
    authorIsGenesisCompleted: data['authorIsGenesisCompleted'] == true,
    forkedFromName: (data['forkedFromName'] ?? '').toString(),
    favorite: data['favorite'] == true,
    active: data['active'] != false,
    version: (data['version'] ?? '1.0.0').toString(),
    flnodesProject: flnodesProject,
    updatedAt: parseTs(updatedAt ?? data['updatedAt']?.toString()),
    createdAt: parseTs(createdAt ?? data['createdAt']?.toString()),
    published: data['published'] == true,
    publishStatus: publishStatusFromApiMap(data),
    publishRemark: publishRemarkFromApiMap(data),
    forkedFromId: forkedFromId,
    forkedFromVersion: forkedFromVersion,
    parentUnpublished: data['parentUnpublished'] == true,
    autoUpdate: data['autoUpdate'] == true,
    isLiked:
        data['isLiked'] == true ||
        data['userHasLiked'] == true ||
        data['likedByUser'] == true ||
        data['liked'] == true,
    likeCount: (data['likeCount'] as num?)?.toInt() ?? 0,
    versionHistory: parseVersionHistoryFromApi(data['versionHistory']),
  );
}

/// A trimmed string, or null when missing or blank.
String? _optionalText(Object? value) {
  final v = value?.toString().trim() ?? '';
  return v.isEmpty ? null : v;
}
