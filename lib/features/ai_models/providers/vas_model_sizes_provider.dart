import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/ai_models/services/vas_model_size_estimator.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'vas_model_sizes_provider.g.dart';

/// Hugging Face–backed download size estimates for login disclosure UI.
@Riverpod(keepAlive: true)
class VasModelSizes extends _$VasModelSizes {
  @override
  VasModelSizeState build() {
    // iOS: the voice model (and its size) changes with the picked language.
    // The microtask runs after the new language is saved to prefs.
    if (VasPlatformModelSettings.isIos) {
      ref.listen(currentVoiceLanguageProvider, (prev, next) {
        if (prev != next) {
          Future.microtask(refresh);
        }
      });
    }
    Future.microtask(_resolve);
    return VasModelSizeState.loading;
  }

  Future<void> _resolve() async {
    final result = await VasModelSizeEstimator().resolve();
    if (ref.mounted) {
      state = result;
    }
  }

  Future<void> refresh() async {
    state = VasModelSizeState.loading;
    await _resolve();
  }
}
