// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tts_audio_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(TtsAudioService)
final ttsAudioServiceProvider = TtsAudioServiceProvider._();

final class TtsAudioServiceProvider
    extends $NotifierProvider<TtsAudioService, bool> {
  TtsAudioServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ttsAudioServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ttsAudioServiceHash();

  @$internal
  @override
  TtsAudioService create() => TtsAudioService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$ttsAudioServiceHash() => r'51c80741843f52ee721168192a9fc888853fd086';

abstract class _$TtsAudioService extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
