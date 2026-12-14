import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/api/plain_dio.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

final _log = Logger('GenesisHaloDisplay');

/// Pushes Genesis embryo stage PNGs to Halo ([ImageLayout]), same path as
/// stage_0 → stage_n during the questionnaire.
Future<void> sendGenesisEmbryoStageToHalo(
  DisplayController display,
  int stage,
) async {
  final clampedStage = stage.clamp(0, GenesisV3Steps.maxEmbryoDisplayStage);
  final assetPath = AvatarConstants.embryoAsset(clampedStage);

  try {
    final byteData = await rootBundle.load(assetPath);
    await display.sendRasterizedImage(byteData.buffer.asUint8List());
  } catch (e) {
    _log.fine('Genesis Halo embryo stage=$clampedStage failed: $e');
  }
}

/// Shows the hatched avatar raster on Halo after hatch reveal.
Future<void> sendGenesisAvatarToHalo(
  DisplayController display,
  Uint8List avatarBytes,
) async {
  if (avatarBytes.isEmpty) {
    return;
  }

  try {
    await display.sendRasterizedImage(avatarBytes);
  } catch (e) {
    _log.fine('Genesis Halo avatar image failed: $e');
  }
}

/// Loads hatched avatar bytes for hatch reveal (cached provider + profile URL).
Future<Uint8List?> loadGenesisHatchAvatarBytes(
  WidgetRef ref, {
  bool invalidateCache = false,
}) async {
  if (invalidateCache) {
    ref.invalidate(cachedAvatarBytesProvider);
    ref.invalidate(cachedHappyBurstAvatarBytesProvider);
  }

  try {
    final bytes = await ref.read(cachedAvatarBytesProvider.future);
    if (bytes != null && bytes.isNotEmpty) {
      return bytes;
    }
  } catch (_) {}

  // The hatch overlay can close while the avatar loads; a WidgetRef is
  // unusable once its widget is gone.
  if (!ref.context.mounted) {
    return null;
  }
  final cached = ref.read(cachedAvatarBytesProvider).value;
  if (cached != null && cached.isNotEmpty) {
    return cached;
  }

  final avatarUrl =
      ref.read(currentUserAvatarUrlProvider) ??
      ref.read(profileProvider).value?.resolvedAvatarUrl;
  if (avatarUrl == null || avatarUrl.isEmpty) {
    return null;
  }

  try {
    final response = await plainDio.get<List<int>>(
      avatarUrl,
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (code) => code != null && code >= 200 && code < 300,
      ),
    );
    final data = response.data;
    if (data != null && data.isNotEmpty) {
      return data is Uint8List ? data : Uint8List.fromList(data);
    }
  } catch (e) {
    _log.fine('Genesis Halo avatar URL fetch failed: $e');
  }

  return null;
}

/// Pushes the hatched avatar to Halo glasses (returns false if bytes missing).
Future<bool> pushGenesisHatchAvatarToHalo(
  WidgetRef ref, {
  bool invalidateCache = false,
}) async {
  final bytes = await loadGenesisHatchAvatarBytes(
    ref,
    invalidateCache: invalidateCache,
  );
  if (bytes == null || bytes.isEmpty || !ref.context.mounted) {
    return false;
  }
  await sendGenesisAvatarToHalo(
    ref.read(displayControllerProvider.notifier),
    bytes,
  );
  return true;
}
