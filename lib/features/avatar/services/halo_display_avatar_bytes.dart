import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';

final _log = Logger('HaloDisplayAvatar');

/// Bytes for Halo encounter / growth raster flashes.
///
/// Order: happy_bust → medium avatar → embryo stage.
Future<Uint8List?> resolveHaloDisplayAvatarBytes(Ref ref) async {
  try {
    final happy = await ref.read(cachedHappyBurstAvatarBytesProvider.future);
    if (happy != null && happy.isNotEmpty) {
      return happy;
    }
  } catch (e, st) {
    _log.fine('happy-burst avatar unavailable: $e', e, st);
  }

  try {
    final cached = await ref.read(cachedAvatarBytesProvider.future);
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
  } catch (e, st) {
    _log.fine('cached avatar unavailable: $e', e, st);
  }

  try {
    final stage = ref
        .read(chatOverlayNotifierProvider)
        .displayedEmbryoStage
        .clamp(0, GenesisV3Steps.maxEmbryoDisplayStage);
    final data = await rootBundle.load(AvatarConstants.embryoAsset(stage));
    return data.buffer.asUint8List();
  } catch (e, st) {
    _log.warning('Embryo avatar fallback failed: $e', e, st);
    return null;
  }
}
