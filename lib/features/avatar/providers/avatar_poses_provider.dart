import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'avatar_poses_provider.g.dart';

/// Avatar poses from the poses API.
///
/// Halo currently uses [AvatarPosesResponse.happyBustMediumUrl] only.
@Riverpod(keepAlive: true)
class AvatarPoses extends _$AvatarPoses {
  @override
  Future<AvatarPosesResponse?> build() async {
    if (!AuthSessionStore.isLoggedIn) {
      return null;
    }
    try {
      return await ref.read(profileRepositoryProvider).fetchAvatarPoses();
    } catch (_) {
      return null;
    }
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}
