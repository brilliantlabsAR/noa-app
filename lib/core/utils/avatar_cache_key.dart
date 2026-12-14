/// Stable cache identity: `avatarId@version`.
///
/// Don't use signed URL query strings — they rotate and bust cache.
/// [avatarId]/[avatarVersion] are optional from WS; when both arrive, cache
/// under this key. Do not invent ids from URLs.
String? buildAvatarCacheKey(String? avatarId, int? avatarVersion) {
  final id = avatarId?.trim() ?? '';
  if (id.isEmpty || avatarVersion == null) {
    return null;
  }
  return '$id@$avatarVersion';
}

/// Suffix that keeps the happy-bust pose apart from the full-body
/// `avatarId@version` picture (map, profile) in the image cache.
const String happyBustCacheKeySuffix = ':happy_bust';

/// `avatarId@version:happy_bust` for the happy-bust pose (Halo, mini-app
/// cards), or null without id + version.
String? buildHappyBustCacheKey(String? avatarId, int? avatarVersion) {
  final base = buildAvatarCacheKey(avatarId, avatarVersion);
  return base == null ? null : '$base$happyBustCacheKeySuffix';
}

/// Map/discover cache key — only when backend sends id+version.
///
/// NPCs without either get `npc:{slug}@1` so asset/network portraits can still
/// share a stable MapLibre / [NoaAvatarCache] key.
String? resolveMapMarkerCacheKey({
  String? avatarId,
  int? avatarVersion,
  bool isNpc = false,
  String? npcSlug,
}) {
  final real = buildAvatarCacheKey(avatarId, avatarVersion);
  if (real != null) {
    return real;
  }

  if (!isNpc) {
    return null;
  }
  final slug = npcSlug?.trim().toLowerCase() ?? '';
  if (slug.isEmpty) {
    return null;
  }
  return 'npc:$slug@1';
}
