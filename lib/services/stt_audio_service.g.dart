// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stt_audio_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SttAudioService)
final sttAudioServiceProvider = SttAudioServiceProvider._();

final class SttAudioServiceProvider
    extends $NotifierProvider<SttAudioService, bool> {
  SttAudioServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sttAudioServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sttAudioServiceHash();

  @$internal
  @override
  SttAudioService create() => SttAudioService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sttAudioServiceHash() => r'ffe343a7915459321213020cb62fe28b2b724381';

abstract class _$SttAudioService extends $Notifier<bool> {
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
