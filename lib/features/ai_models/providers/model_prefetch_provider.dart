import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/services/model_prefetch_coordinator.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';

/// Keep-alive coordinator for VAS model prefetch / session load.
final modelPrefetchCoordinatorProvider = Provider<ModelPrefetchCoordinator>((
  ref,
) {
  final coordinator = ModelPrefetchCoordinator(ref);
  coordinator.registerLifecycleObserver();
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

/// Post-login resident VAS model load (parallel with BLE reconnect).
final vasSessionModelCoordinatorProvider = Provider<VasSessionModelCoordinator>(
  (ref) {
    return ref.read(modelPrefetchCoordinatorProvider).sessionCoordinator;
  },
);

/// Schedules post-login resident session load when logged in.
void scheduleModelPrefetchIfNeeded(Ref ref) {
  if (!VasCapability.isPlatformSupported()) {
    return;
  }
  scheduleMicrotask(() {
    if (!ref.mounted) {
      return;
    }
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    ref.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
  });
}
