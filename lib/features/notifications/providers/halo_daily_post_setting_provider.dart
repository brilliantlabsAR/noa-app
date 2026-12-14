import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/notifications_repository.dart';

/// Settings "Daily post on Halo" switch: `halo_daily_post` on the server
/// (default true). Off: no public post a day on Halo; replies and DMs to
/// you still show. Re-read each time Settings shows it (auto-dispose).
class HaloDailyPostSettingNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() {
    return ref.read(notificationsRepositoryProvider).fetchHaloDailyPost();
  }

  /// Flips at once and saves; a failed save restores the old value and
  /// rethrows.
  Future<void> set(bool enabled) async {
    final previous = state.value;
    state = AsyncData(enabled);
    try {
      final stored = await ref
          .read(notificationsRepositoryProvider)
          .setHaloDailyPost(enabled);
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

final haloDailyPostSettingProvider =
    AsyncNotifierProvider.autoDispose<HaloDailyPostSettingNotifier, bool>(
      HaloDailyPostSettingNotifier.new,
    );
