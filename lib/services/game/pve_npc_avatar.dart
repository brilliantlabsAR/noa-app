import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:noa/core/api/plain_dio.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/widgets/remote_network_image.dart';

/// NPC invite avatar (network URL or bundled asset). Encounter screens skip
/// the bundled asset for NPCs — see [EncounterOpponentAvatar.isNpc].
String resolvePvcNpcAvatarUrl(Map<String, dynamic> source) {
  final url =
      pveString(source, 'npc_avatar_url') ?? pveString(source, 'image_url');
  if (url != null) {
    return url;
  }
  return AvatarConstants.pvcNpcDefaultAvatarAsset;
}

bool isLocalAvatarAssetPath(String value) {
  return value.startsWith('assets/');
}

/// Loads opponent avatar bytes for UI and glasses (HTTP or [rootBundle] asset).
Future<Uint8List?> loadPvcNpcAvatarBytes(String avatarUrl) async {
  final trimmed = avatarUrl.trim();
  if (trimmed.isEmpty) {
    return loadPvcNpcAvatarBytes(AvatarConstants.pvcNpcDefaultAvatarAsset);
  }
  if (isLocalAvatarAssetPath(trimmed)) {
    try {
      final data = await rootBundle.load(trimmed);
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }
  // Same URL the overlay portrait already fetched (Y/N step, combat HUD):
  // reuse those bytes instead of downloading ~1 MB again for the glasses.
  final cached = RemoteNetworkImage.cachedBytes(trimmed);
  if (cached != null && cached.isNotEmpty) {
    return cached;
  }
  try {
    final response = await plainDio.get<List<int>>(
      trimmed,
      options: Options(
        responseType: ResponseType.bytes,
        validateStatus: (code) => code != null && code >= 200 && code < 300,
      ),
    );
    final data = response.data;
    if (data != null && data.isNotEmpty) {
      final bytes = data is Uint8List ? data : Uint8List.fromList(data);
      RemoteNetworkImage.primeCache(trimmed, bytes);
      return bytes;
    }
  } catch (_) {}
  return null;
}
