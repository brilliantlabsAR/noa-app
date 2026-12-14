import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_provider.dart';

/// Registers prefetch lifecycle when auth succeeds.
///
/// Does not eagerly instantiate [voiceActivityServiceProvider] — BLE connect,
/// glassless, and LiveKit paths call [VoiceActivityService.preloadModels] when
/// VAS is actually needed.
final vasSessionLoadBootstrapProvider = Provider<void>((ref) {
  ref.watch(modelPrefetchCoordinatorProvider);

  ref.listen<bool>(appStateManagerProvider.select((s) => s.isLoggedIn), (
    previous,
    isLoggedIn,
  ) {
    if (!isLoggedIn) {
      return;
    }
    scheduleModelPrefetchIfNeeded(ref);
  }, fireImmediately: true);
});
