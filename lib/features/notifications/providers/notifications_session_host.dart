import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notifications_session_host.g.dart';

/// Keeps [notificationsListProvider] alive and loads inbox once per login.
@Riverpod(keepAlive: true)
void notificationsSessionHost(Ref ref) {
  if (!AuthSessionStore.isLoggedIn) {
    return;
  }
  ref.watch(notificationsListProvider);
}
