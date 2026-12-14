import 'package:logging/logging.dart';
import 'package:noa/features/notifications/services/fcm_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'push_token_service.g.dart';

final _log = Logger('PushTokenService');

/// Thin adapter that forwards push-notification lifecycle calls to [FcmService].
@Riverpod(keepAlive: true)
class PushTokenService extends _$PushTokenService {
  @override
  void build() {}

  /// Sync any FCM token that arrived before the user logged in.
  Future<void> syncPendingToken() async {
    try {
      await ref.read(fcmServiceProvider.notifier).syncPendingToken();
    } catch (e) {
      _log.warning('syncPendingToken error: $e');
    }
  }
}
