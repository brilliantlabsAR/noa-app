import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/notifications_repository.dart';

/// Settings "Friend activity" switch: `notify_friend_activity` on the server
/// (`/api/users/me/notification-settings/`, default true). Off means the
/// server sends no friend activity alerts at all, held ones included.
/// Re-read each time Settings shows it (auto-dispose).
class FriendActivitySettingNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() {
    return ref
        .read(notificationsRepositoryProvider)
        .fetchNotifyFriendActivity();
  }

  /// Flips the switch at once and saves it; a failed save puts the old
  /// value back and rethrows so the caller can say so.
  Future<void> set(bool enabled) async {
    final previous = state.value;
    state = AsyncData(enabled);
    try {
      final stored = await ref
          .read(notificationsRepositoryProvider)
          .setNotifyFriendActivity(enabled);
      if (ref.mounted) {
        state = AsyncData(stored);
      }
    } catch (_) {
      if (ref.mounted && previous != null) {
        state = AsyncData(previous);
      }
      rethrow;
    }
  }
}

final friendActivitySettingProvider =
    AsyncNotifierProvider.autoDispose<FriendActivitySettingNotifier, bool>(
      FriendActivitySettingNotifier.new,
    );
