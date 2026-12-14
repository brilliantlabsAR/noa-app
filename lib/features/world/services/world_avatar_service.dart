import 'package:logging/logging.dart';
import 'package:noa/models/records/user_avatar.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'world_avatar_service.g.dart';

/// Avatar metadata — profile `avatar` URL is preferred; legacy table lookup removed.
class WorldAvatarService {
  final _log = Logger('WorldAvatarService');

  String getCircularMarkerUrl(
    String userId,
    String fileId, {
    int size = 64,
    String bucketId = 'avatars',
    String borderColor = 'FFFFFF',
    int borderWidth = 3,
  }) {
    return getFallbackMarkerUrl(size: size);
  }

  Future<UserAvatar?> getUserAvatar(String userId) async {
    _log.fine('Legacy avatar table skipped for $userId');
    return null;
  }

  Future<Map<String, UserAvatar>> getUserAvatars(List<String> userIds) async {
    if (userIds.isEmpty) {
      return {};
    }
    return {};
  }

  String getFallbackMarkerUrl({int size = 64}) {
    return 'assets/images/embryo/stage_0.png';
  }
}

@riverpod
WorldAvatarService worldAvatarService(Ref ref) {
  return WorldAvatarService();
}
