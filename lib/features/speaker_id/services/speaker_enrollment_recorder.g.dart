// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'speaker_enrollment_recorder.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Captures mono 16 kHz PCM for speaker enrollment (Halo LC3 or phone mic).

@ProviderFor(speakerEnrollmentRecorder)
final speakerEnrollmentRecorderProvider = SpeakerEnrollmentRecorderProvider._();

/// Captures mono 16 kHz PCM for speaker enrollment (Halo LC3 or phone mic).

final class SpeakerEnrollmentRecorderProvider
    extends
        $FunctionalProvider<
          SpeakerEnrollmentRecorder,
          SpeakerEnrollmentRecorder,
          SpeakerEnrollmentRecorder
        >
    with $Provider<SpeakerEnrollmentRecorder> {
  /// Captures mono 16 kHz PCM for speaker enrollment (Halo LC3 or phone mic).
  SpeakerEnrollmentRecorderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakerEnrollmentRecorderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speakerEnrollmentRecorderHash();

  @$internal
  @override
  $ProviderElement<SpeakerEnrollmentRecorder> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SpeakerEnrollmentRecorder create(Ref ref) {
    return speakerEnrollmentRecorder(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SpeakerEnrollmentRecorder value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SpeakerEnrollmentRecorder>(value),
    );
  }
}

String _$speakerEnrollmentRecorderHash() =>
    r'd7eadddd69455ceb67d7ba85b261ccaf68448801';
