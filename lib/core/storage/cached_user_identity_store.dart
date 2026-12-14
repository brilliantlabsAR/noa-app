import 'package:logging/logging.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';

final _log = Logger('CachedUserIdentityStore');

/// Lean identity fields persisted in MMKV for cold-start UI (settings/avatar).
///
/// Full profile / genesis / stats stay in memory via API. Tokens stay in
/// [SecureTokenStorage] — never store JWTs here.
class CachedUserIdentity {
  const CachedUserIdentity({
    required this.userId,
    required this.email,
    required this.name,
    this.avatarName = '',
    required this.avatarUrl,
    this.avatarCacheKey,
    required this.isUserOnboarded,
  });

  final String userId;
  final String email;
  final String name;
  final String avatarName;
  final String avatarUrl;
  final String? avatarCacheKey;
  final bool isUserOnboarded;

  /// Avatar name, else person display name — enough to know they already named.
  String get resolvedNamedPortraitName {
    final avatar = avatarName.trim();
    if (avatar.isNotEmpty) {
      return avatar;
    }
    return name.trim();
  }

  factory CachedUserIdentity.fromProfile(UserProfileDetail profile) {
    final userId = profile.userId.trim();
    return CachedUserIdentity(
      userId: userId,
      email: profile.email.trim(),
      name: profile.name.trim(),
      avatarName: profile.avatarName.trim(),
      avatarUrl: profile.resolvedAvatarUrl ?? '',
      avatarCacheKey: profile.resolvedAvatarCacheKey,
      isUserOnboarded: profile.isUserOnboarded,
    );
  }

  factory CachedUserIdentity.fromJson(Map<String, dynamic> json) {
    final key = (json['avatarCacheKey'] as String?)?.trim();
    return CachedUserIdentity(
      userId: (json['userId'] as String?)?.trim() ?? '',
      email: (json['email'] as String?)?.trim() ?? '',
      name: (json['name'] as String?)?.trim() ?? '',
      avatarName: (json['avatarName'] as String?)?.trim() ?? '',
      avatarUrl: (json['avatarUrl'] as String?)?.trim() ?? '',
      avatarCacheKey: (key != null && key.isNotEmpty) ? key : null,
      isUserOnboarded: json['isUserOnboarded'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'email': email,
    'name': name,
    if (avatarName.trim().isNotEmpty) 'avatarName': avatarName.trim(),
    'avatarUrl': avatarUrl,
    if (avatarCacheKey != null) 'avatarCacheKey': avatarCacheKey,
    'isUserOnboarded': isUserOnboarded,
  };

  /// Minimal [UserProfileDetail] for instant chrome before `/users/me/` returns.
  UserProfileDetail toMinimalProfile() {
    AvatarImages? images;
    final url = avatarUrl.trim();
    final key = avatarCacheKey?.trim() ?? '';
    if (url.isNotEmpty && key.contains('@')) {
      final at = key.lastIndexOf('@');
      final id = key.substring(0, at).trim();
      final ver = int.tryParse(key.substring(at + 1).trim());
      if (id.isNotEmpty && ver != null) {
        images = AvatarImages(
          avatarId: id,
          avatarVersion: ver,
          avatars: AvatarSizeUrls(medium: url),
        );
      }
    }
    if (images == null && url.isNotEmpty) {
      images = AvatarImages(avatars: AvatarSizeUrls(medium: url));
    }
    final namedHatched =
        isUserOnboarded &&
        url.isNotEmpty &&
        resolvedNamedPortraitName.isNotEmpty;
    return UserProfileDetail(
      userId: userId,
      email: email,
      name: name,
      avatarName: resolvedNamedPortraitName,
      avatarImages: images,
      genesisState: namedHatched ? 'hatched' : '',
      isGenesisCompleted: namedHatched,
      isUserOnboarded: isUserOnboarded,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CachedUserIdentity &&
        other.userId == userId &&
        other.email == email &&
        other.name == name &&
        other.avatarName == avatarName &&
        other.avatarUrl == avatarUrl &&
        other.avatarCacheKey == avatarCacheKey &&
        other.isUserOnboarded == isUserOnboarded;
  }

  @override
  int get hashCode => Object.hash(
    userId,
    email,
    name,
    avatarName,
    avatarUrl,
    avatarCacheKey,
    isUserOnboarded,
  );
}

/// MMKV-backed identity cache. Sync reads after [AppStorage.init].
abstract final class CachedUserIdentityStore {
  static AppStorage get _storage => AppStorage.instance;

  static CachedUserIdentity? read() {
    final json = _storage.getJson(StorageKeys.cachedUserIdentity);
    if (json == null) {
      return null;
    }
    try {
      final identity = CachedUserIdentity.fromJson(json);
      if (identity.userId.isEmpty) {
        return null;
      }
      return identity;
    } catch (e) {
      _log.warning('Failed to decode cached user identity: $e');
      return null;
    }
  }

  /// Writes when different from the current blob. Returns `true` if written.
  static Future<bool> writeIfChanged(CachedUserIdentity identity) async {
    if (identity.userId.isEmpty) {
      return false;
    }
    final current = read();
    if (current == identity) {
      return false;
    }
    await _storage.setJson(StorageKeys.cachedUserIdentity, identity.toJson());
    _log.fine('Cached user identity updated for ${identity.userId}');
    return true;
  }

  static Future<void> clear() async {
    if (_storage.containsKey(StorageKeys.cachedUserIdentity)) {
      await _storage.delete(StorageKeys.cachedUserIdentity);
      _log.fine('Cached user identity cleared');
    }
  }
}
