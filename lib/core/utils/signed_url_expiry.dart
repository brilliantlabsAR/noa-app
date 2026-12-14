/// Expiry of a Google Cloud Storage signed URL, read from the URL itself.
///
/// The backend serves every avatar / NPC image as a signed URL valid for 60
/// minutes. A URL saved on the phone (an inbox invite, a cached map pin) can
/// outlive it and then loads as 403. This reads the expiry the URL carries:
/// - V4: `X-Goog-Date` (`yyyyMMddTHHmmssZ`, UTC) + `X-Goog-Expires` (seconds)
/// - V2: `Expires` (unix seconds)
///
/// Returns null for an unsigned URL or one whose fields cannot be read — the
/// caller should then treat it as usable.
DateTime? signedUrlExpiresAt(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasQuery) {
    return null;
  }
  // Query keys are case-sensitive on the wire but not in practice.
  final params = <String, String>{
    for (final e in uri.queryParameters.entries) e.key.toLowerCase(): e.value,
  };

  final goDate = params['x-goog-date'];
  final goExpires = int.tryParse(params['x-goog-expires'] ?? '');
  if (goDate != null && goExpires != null) {
    final signedAt = _parseGoogDate(goDate);
    if (signedAt != null) {
      return signedAt.add(Duration(seconds: goExpires));
    }
  }

  final v2 = int.tryParse(params['expires'] ?? '');
  if (v2 != null) {
    return DateTime.fromMillisecondsSinceEpoch(v2 * 1000, isUtc: true);
  }
  return null;
}

/// True when [url] is signed and its signature has expired, or will within
/// [margin] (time to fetch and draw it). Unsigned / unreadable URLs: false.
bool isSignedUrlExpired(
  String url, {
  DateTime? now,
  Duration margin = const Duration(minutes: 1),
}) {
  final expiresAt = signedUrlExpiresAt(url);
  if (expiresAt == null) {
    return false;
  }
  final at = (now ?? DateTime.now()).toUtc().add(margin);
  return !at.isBefore(expiresAt);
}

/// `20261006T113640Z` → UTC [DateTime]; null when malformed.
DateTime? _parseGoogDate(String value) {
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})Z$')
      .firstMatch(value.trim());
  if (m == null) {
    return null;
  }
  int part(int i) => int.parse(m.group(i)!);
  return DateTime.utc(part(1), part(2), part(3), part(4), part(5), part(6));
}

/// Byte-cache identity for an image URL.
///
/// NPC art (`…/storage/npc/…`) is re-signed by every payload — invite, map
/// pin, session — so the same picture arrives under a new query string each
/// time. Its key is the object path without the signature, so a re-signed
/// link is a cache hit instead of a fresh download behind a loader. Every
/// other URL keys on itself: user avatars keep one path while their picture
/// changes, so a path key could show a stale avatar.
String imageCacheKey(String url) {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasQuery || !uri.path.contains('/storage/npc/')) {
    return trimmed;
  }
  return '${uri.scheme}://${uri.host}${uri.path}';
}
