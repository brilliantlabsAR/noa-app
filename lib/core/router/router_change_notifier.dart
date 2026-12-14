import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/models/records/user_avatar.dart';

/// A ChangeNotifier that bridges Riverpod state management with GoRouter's
/// refreshListenable system. This allows GoRouter to automatically refresh
/// when important app state changes occur.
class RouterChangeNotifier extends ChangeNotifier {
  late final ProviderSubscription<AppState> _subscription;
  late final ProviderSubscription<AsyncValue<UserAvatar?>> _avatarSubscription;

  RouterChangeNotifier(Ref ref) {
    // Listen to AppState changes and notify GoRouter when they occur
    _subscription = ref.listen<AppState>(appStateManagerProvider, (
      previous,
      next,
    ) {
      // Only notify for state changes that should trigger route re-evaluation
      if (_shouldTriggerRefresh(previous, next)) {
        notifyListeners();
      }
    });

    // Also refresh routing when the current user's avatar becomes known/changes.
    // This enables flows like "force /avatar/hatch until avatar exists".
    _avatarSubscription = ref.listen<AsyncValue<UserAvatar?>>(
      currentUserAvatarNotifierProvider,
      (previous, next) {
        if (_shouldTriggerAvatarRefresh(previous, next)) {
          notifyListeners();
        }
      },
    );
  }

  /// Determines if a state change should trigger a router refresh.
  /// We only want to refresh for changes that affect routing logic.
  bool _shouldTriggerRefresh(AppState? previous, AppState next) {
    // Always refresh on first state load
    if (previous == null) return true;

    // Refresh for authentication state changes
    if (previous.isLoggedIn != next.isLoggedIn) {
      return true;
    }

    if (previous.authStatus != next.authStatus) {
      return true;
    }

    // Refresh for service state changes that might affect routing
    if (previous.serviceStatus != next.serviceStatus) {
      return true;
    }

    // Refresh for Bluetooth connection state changes
    if (previous.isBluetoothConnected != next.isBluetoothConnected ||
        previous.connectedDeviceName != next.connectedDeviceName) {
      return true;
    }

    // Onboarding refresh removed — onboarding is now modular on homepage

    // Refresh for startup completion changes
    if (previous.isStartupComplete != next.isStartupComplete) {
      return true;
    }

    return false;
  }

  bool _shouldTriggerAvatarRefresh(
    AsyncValue<UserAvatar?>? previous,
    AsyncValue<UserAvatar?> next,
  ) {
    if (previous == null) return true;

    if (previous.isLoading != next.isLoading) return true;
    if (previous.hasError != next.hasError) return true;

    final prevId = previous.asData?.value?.fileId;
    final nextId = next.asData?.value?.fileId;
    if (prevId != nextId) return true;

    // A transition between null and non-null avatar is important even if fileId is null.
    final prevNull = previous.asData?.value == null && previous.asData != null;
    final nextNull = next.asData?.value == null && next.asData != null;
    if (prevNull != nextNull) return true;

    return false;
  }

  @override
  void dispose() {
    _subscription.close();
    _avatarSubscription.close();
    super.dispose();
  }
}
