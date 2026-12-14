import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/providers/avatar_poses_provider.dart';
import 'package:noa/features/avatar/providers/hatched_avatar_gate_profile.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/world/services/world_avatar_service.dart';
import 'package:noa/models/records/user_avatar.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_user_avatar_provider.g.dart';

final _log = Logger('CurrentUserAvatar');

/// Legacy Appwrite avatar record (skipped when a CDN URL exists).
@Riverpod(keepAlive: true)
class CurrentUserAvatarNotifier extends _$CurrentUserAvatarNotifier {
  @override
  Future<UserAvatar?> build() async {
    final userId =
        ref.watch(currentUserIdProvider) ??
        ref.watch(appStateManagerProvider.select((s) => s.userId));
    if (userId == null || userId.isEmpty) {
      return null;
    }

    final avatarUrl = ref.watch(currentUserAvatarUrlProvider);
    if (avatarUrl != null && avatarUrl.isNotEmpty) {
      return null;
    }

    final avatarService = ref.watch(worldAvatarServiceProvider);
    return avatarService.getUserAvatar(userId);
  }

  Future<void> refreshAvatar() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }
}

/// [cachedAvatarBytesProvider] watches [chatOverlayNotifierProvider], so
/// invalidating it from that notifier is a circular dependency. Run after the
/// overlay call stack has unwound.
void invalidateHatchedAvatarCachesDeferred({
  required bool Function() isMounted,
  required void Function() invalidate,
}) {
  Future<void>.delayed(Duration.zero, () {
    if (!isMounted()) {
      return;
    }
    invalidate();
  });
}

/// Cached medium avatar bytes.
///
/// Disk + [NoaAvatarCache] under `avatarId@version` (not the signed URL).
@Riverpod(keepAlive: true)
class CachedAvatarBytes extends _$CachedAvatarBytes {
  static const _avatarFileName = 'cached_avatar.png';
  static const _fileIdFileName = 'cached_avatar_id.txt';

  @override
  Future<Uint8List?> build() async {
    final (
      showingQuestionnaire: showingQuestionnaire,
      genesisHatchRevealPending: genesisHatchRevealPending,
      genesisHatchMeetPrompt: genesisHatchMeetPrompt,
      v3CurrentStep: v3CurrentStep,
      v3State: v3State,
      v3Scenario: v3Scenario,
      genesisSubmitError: genesisSubmitError,
    ) = ref.watch(
      chatOverlayNotifierProvider.select(
        (o) => (
          showingQuestionnaire: o.showingQuestionnaire,
          genesisHatchRevealPending: o.genesisHatchRevealPending,
          genesisHatchMeetPrompt: o.genesisHatchMeetPrompt,
          v3CurrentStep: o.v3CurrentStep,
          v3State: o.v3State,
          v3Scenario: o.v3Scenario,
          genesisSubmitError: o.genesisSubmitError,
        ),
      ),
    );
    final profile = ref.watch(hatchedGateProfileProvider);
    final hatchingInProgress = ref
        .watch(hatchingStateProvider)
        .showsHatchedAvatarUnderBlast;
    final scenario = v3Scenario?.trim() ?? '';
    if (!shouldExposeHatchedAvatarBytes(
      profile: profile,
      showingQuestionnaire: showingQuestionnaire,
      genesisHatchRevealPending: genesisHatchRevealPending,
      genesisHatchMeetPrompt: genesisHatchMeetPrompt,
      v3CurrentStep: v3CurrentStep,
      hatchingInProgress: hatchingInProgress,
      chatGenesisState: v3State,
      namePromptReady: scenario.isNotEmpty,
      namePromptLoadFailed:
          genesisSubmitError == InteractionConstants.genesisNamePromptLoadError,
      hatchRevealedThisSession: ref
          .read(hatchingStateProvider.notifier)
          .blastAlreadyShown,
    )) {
      return null;
    }
    final profileGenesisDone = profileGenesisNamingComplete(profile);
    final genesisComplete =
        profileGenesisDone ||
        v3State == GenesisV3State.readyToHatch ||
        v3State == GenesisV3State.hatched;
    if (!genesisComplete) {
      return null;
    }

    final cacheKey =
        ref.watch(currentUserAvatarCacheKeyProvider) ??
        profile?.resolvedAvatarCacheKey;
    final avatarUrl =
        ref.watch(currentUserAvatarUrlProvider) ?? profile?.resolvedAvatarUrl;
    if (cacheKey == null ||
        cacheKey.isEmpty ||
        avatarUrl == null ||
        avatarUrl.isEmpty) {
      return null;
    }

    final diskBytes = await _loadFromDisk();
    final cachedKey = await _loadCachedFileId();
    if (cachedKey == cacheKey && diskBytes != null) {
      NoaAvatarCache.prime(cacheKey, diskBytes);
      return diskBytes;
    }

    final bytes = await NoaAvatarCache.load(cacheKey: cacheKey, url: avatarUrl);
    if (bytes != null && bytes.isNotEmpty) {
      await _saveToDisk(bytes, cacheKey);
      return bytes;
    }

    // Disk holds a different avatar (cachedKey != cacheKey — e.g. the one
    // before this hatch). Never show it or file it under the new key, or the
    // old avatar sticks for the session; the next rebuild fetches again.
    _log.info(
      'Avatar fetch failed for $cacheKey — not reusing disk avatar $cachedKey',
    );
    return null;
  }

  Future<void> _saveToDisk(Uint8List bytes, String fileId) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      final idFile = File('${dir.path}/$_fileIdFileName');
      await avatarFile.writeAsBytes(bytes, flush: true);
      await idFile.writeAsString(fileId, flush: true);
    } catch (_) {}
  }

  Future<Uint8List?> _loadFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      if (await avatarFile.exists()) {
        final bytes = await avatarFile.readAsBytes();
        if (bytes.isNotEmpty) {
          return bytes;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _loadCachedFileId() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final idFile = File('${dir.path}/$_fileIdFileName');
      if (await idFile.exists()) {
        return await idFile.readAsString();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearDiskCache() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      final idFile = File('${dir.path}/$_fileIdFileName');
      if (await avatarFile.exists()) {
        await avatarFile.delete();
      }
      if (await idFile.exists()) {
        await idFile.delete();
      }
    } catch (_) {}
  }
}

/// Cached happy-bust bytes from the poses API.
@Riverpod(keepAlive: true)
class CachedHappyBurstAvatarBytes extends _$CachedHappyBurstAvatarBytes {
  static const _avatarFileName = 'cached_avatar_happy_burst.png';
  static const _fileIdFileName = 'cached_avatar_happy_burst_id.txt';

  @override
  Future<Uint8List?> build() async {
    final poses = await ref.watch(avatarPosesProvider.future);
    final url = poses?.happyBustMediumUrl;
    final cacheKey = poses?.happyBustCacheKey;
    if (url == null || url.isEmpty || cacheKey == null || cacheKey.isEmpty) {
      return null;
    }

    final diskBytes = await _loadFromDisk();
    final cachedKey = await _loadCachedFileId();
    if (cachedKey == cacheKey && diskBytes != null) {
      NoaAvatarCache.prime(cacheKey, diskBytes);
      return diskBytes;
    }

    final bytes = await NoaAvatarCache.load(cacheKey: cacheKey, url: url);
    if (bytes != null && bytes.isNotEmpty) {
      await _saveToDisk(bytes, cacheKey);
      return bytes;
    }
    // Same rule as the avatar: a bust for a different key is not this one.
    return null;
  }

  Future<void> _saveToDisk(Uint8List bytes, String fileId) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      final idFile = File('${dir.path}/$_fileIdFileName');
      await avatarFile.writeAsBytes(bytes, flush: true);
      await idFile.writeAsString(fileId, flush: true);
    } catch (_) {}
  }

  Future<Uint8List?> _loadFromDisk() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      if (await avatarFile.exists()) {
        final bytes = await avatarFile.readAsBytes();
        if (bytes.isNotEmpty) {
          return bytes;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _loadCachedFileId() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final idFile = File('${dir.path}/$_fileIdFileName');
      if (await idFile.exists()) {
        return await idFile.readAsString();
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearDiskCache() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final avatarFile = File('${dir.path}/$_avatarFileName');
      final idFile = File('${dir.path}/$_fileIdFileName');
      if (await avatarFile.exists()) {
        await avatarFile.delete();
      }
      if (await idFile.exists()) {
        await idFile.delete();
      }
    } catch (_) {}
  }
}
