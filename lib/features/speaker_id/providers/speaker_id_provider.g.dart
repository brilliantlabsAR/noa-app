// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'speaker_id_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Global speaker verification service — enrollment + runtime verify.

@ProviderFor(SpeakerIdNotifier)
final speakerIdNotifierProvider = SpeakerIdNotifierProvider._();

/// Global speaker verification service — enrollment + runtime verify.
final class SpeakerIdNotifierProvider
    extends $NotifierProvider<SpeakerIdNotifier, SpeakerIdService> {
  /// Global speaker verification service — enrollment + runtime verify.
  SpeakerIdNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakerIdNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speakerIdNotifierHash();

  @$internal
  @override
  SpeakerIdNotifier create() => SpeakerIdNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SpeakerIdService value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SpeakerIdService>(value),
    );
  }
}

String _$speakerIdNotifierHash() => r'45bc94a5a98cfa533af8a78249f6508c05acd0d0';

/// Global speaker verification service — enrollment + runtime verify.

abstract class _$SpeakerIdNotifier extends $Notifier<SpeakerIdService> {
  SpeakerIdService build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SpeakerIdService, SpeakerIdService>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SpeakerIdService, SpeakerIdService>,
              SpeakerIdService,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
