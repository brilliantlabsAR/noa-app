import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/features/programs/services/programs_publish_service.dart';

final _log = Logger('ProgramLikes');

bool _readUserLiked(Map<String, dynamic> program) {
  return program['isLiked'] == true ||
      program['userHasLiked'] == true ||
      program['likedByUser'] == true ||
      program['liked'] == true;
}

int _readLikeCount(Map<String, dynamic> program) {
  return (program['likeCount'] as num?)?.toInt() ?? 0;
}

/// Whether the current user has liked [programId].
final programLikeProvider = FutureProvider.family<bool, String>((
  ref,
  programId,
) async {
  final userId = ref.watch(appStateManagerProvider.select((s) => s.userId));
  if (userId == null || userId.isEmpty) {
    return false;
  }

  try {
    final program = await ref
        .read(programsRepositoryProvider)
        .getProgram(programId);
    return _readUserLiked(program);
  } catch (e) {
    return false;
  }
});

/// Total like count for [programId].
final programLikeCountProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, programId) async {
    try {
      final program = await ref
          .read(programsRepositoryProvider)
          .getProgram(programId);
      return _readLikeCount(program);
    } catch (e) {
      return 0;
    }
  },
);

/// Like/unlike API — keepAlive so async work never uses a disposed [WidgetRef].
final programLikesControllerProvider =
    NotifierProvider<ProgramLikesController, void>(ProgramLikesController.new);

class ProgramLikesController extends Notifier<void> {
  final Set<String> _inFlight = {};

  @override
  void build() {}

  Future<void> toggle(String programId, {bool? isCurrentlyLiked}) async {
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null) {
      return;
    }

    if (_inFlight.contains(programId)) {
      return;
    }
    _inFlight.add(programId);

    final bool wasLiked;
    if (isCurrentlyLiked != null) {
      wasLiked = isCurrentlyLiked;
    } else {
      wasLiked = await ref.read(programLikeProvider(programId).future);
    }

    final previousCount = _currentLikeCount(programId);
    final optimisticLiked = !wasLiked;
    final optimisticCount = optimisticLiked
        ? previousCount + 1
        : (previousCount - 1).clamp(0, 1 << 30);

    _applyLikeStateToCatalog(
      likedProgramId: programId,
      isLiked: optimisticLiked,
      likeCount: optimisticCount,
    );

    try {
      final publishService = ref.read(programsPublishServiceProvider);
      // Server toggles regardless of client intent; apply response as source of truth.
      final result = await publishService.toggleLikeCount(programId: programId);

      _applyLikeStateToCatalog(
        likedProgramId: programId,
        isLiked: result.isLiked,
        likeCount: result.likeCount,
      );
    } catch (e) {
      _log.warning('toggleProgramLike failed: $e');
      _applyLikeStateToCatalog(
        likedProgramId: programId,
        isLiked: wasLiked,
        likeCount: previousCount,
      );
    } finally {
      _inFlight.remove(programId);
      ref.invalidate(programLikeProvider(programId));
      ref.invalidate(programLikeCountProvider(programId));
    }
  }

  int _currentLikeCount(String programId) {
    final publishedState = ref.read(publishedProgramsCatalogProvider);
    if (publishedState case AsyncData<List<Program>>(:final value)) {
      for (final program in value) {
        if (program.id == programId) {
          return program.likeCount;
        }
      }
    }

    for (final program
        in ref.read(programsNotifierProvider).programsById.values) {
      if (program.id == programId || program.forkedFromId == programId) {
        return program.likeCount;
      }
    }
    return 0;
  }

  void _applyLikeStateToCatalog({
    required String likedProgramId,
    required bool isLiked,
    required int likeCount,
  }) {
    final libraryNotifier = ref.read(programsNotifierProvider.notifier);
    for (final program
        in ref.read(programsNotifierProvider).programsById.values) {
      if (program.id == likedProgramId ||
          program.forkedFromId == likedProgramId) {
        libraryNotifier.updateProgram(
          program.copyWith(isLiked: isLiked, likeCount: likeCount),
        );
      }
    }

    ref
        .read(publishedProgramsCatalogProvider.notifier)
        .patchLike(
          programId: likedProgramId,
          isLiked: isLiked,
          likeCount: likeCount,
        );
  }
}

/// Toggle like/unlike for [programId].
///
/// Delegates to [programLikesControllerProvider] so the API call can finish
/// after the info sheet closes without touching a disposed [WidgetRef].
Future<void> toggleProgramLike(
  String programId,
  Ref ref, {
  bool? isCurrentlyLiked,
}) {
  return ref
      .read(programLikesControllerProvider.notifier)
      .toggle(programId, isCurrentlyLiked: isCurrentlyLiked);
}

/// Resolves the name of a program by its ID (store attribution).
final originalProgramNameProvider = FutureProvider.family<String?, String>((
  ref,
  programId,
) async {
  if (programId.isEmpty) {
    return null;
  }

  try {
    final program = await ref
        .read(programsRepositoryProvider)
        .getProgram(programId);
    final name = program['name']?.toString();
    if (name != null && name.isNotEmpty) {
      return name;
    }
    return null;
  } catch (e) {
    return null;
  }
});
