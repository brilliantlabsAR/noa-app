// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'audio_output_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AudioSwitchingStatus)
final audioSwitchingStatusProvider = AudioSwitchingStatusProvider._();

final class AudioSwitchingStatusProvider
    extends $NotifierProvider<AudioSwitchingStatus, bool> {
  AudioSwitchingStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'audioSwitchingStatusProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$audioSwitchingStatusHash();

  @$internal
  @override
  AudioSwitchingStatus create() => AudioSwitchingStatus();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$audioSwitchingStatusHash() =>
    r'fa0e1fb0320b8a086399c24e8851832be53b577b';

abstract class _$AudioSwitchingStatus extends $Notifier<bool> {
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

@ProviderFor(AudioOutput)
final audioOutputProvider = AudioOutputProvider._();

final class AudioOutputProvider extends $NotifierProvider<AudioOutput, String> {
  AudioOutputProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'audioOutputProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$audioOutputHash();

  @$internal
  @override
  AudioOutput create() => AudioOutput();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$audioOutputHash() => r'2e110d6543b68a9ccffda9aadb77440c1440ca00';

abstract class _$AudioOutput extends $Notifier<String> {
  String build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<String, String>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<String, String>,
              String,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
