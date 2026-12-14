import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/access_token_refresher.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// The primary [ApiClient] provider.
///
/// Wires up token storage, connectivity monitoring, and all interceptors.
/// Use `ref.read(apiClientProvider)` to make API calls.
final apiClientProvider = Provider<ApiClient>((ref) {
  final tokenStorage = ref.read(secureTokenStorageProvider);
  final connectivityService = ref.read(connectivityMonitoringServiceProvider);

  return ApiClient(
    tokenStorage: tokenStorage,
    connectivityService: connectivityService,
    onAuthExpired: ({required bool sessionReplaced, required bool suspended}) {
      final appState = ref.read(appStateManagerProvider);
      if (!appState.isLoggedIn) {
        return;
      }
      if (suspended) {
        LocalNotification.showWarning(
          'Your account is suspended. Contact hello@brilliant.xyz for help.',
        );
      } else if (sessionReplaced) {
        LocalNotification.showWarning('Signed in on another device');
      }
      // Old device must leave immediately; only the new login stays signed in.
      unawaited(ref.read(appStateManagerProvider.notifier).logout());
    },
  );
});

/// Shared JWT refresh used by HTTP 401 recovery and WebSocket reconnect.
final accessTokenRefresherProvider = Provider<AccessTokenRefresher>((ref) {
  return ref.read(apiClientProvider).accessTokenRefresher;
});
