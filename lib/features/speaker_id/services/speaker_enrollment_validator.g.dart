// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'speaker_enrollment_validator.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Validates enrollment audio: RMS → VAD → Whisper STT → embed.

@ProviderFor(speakerEnrollmentValidator)
final speakerEnrollmentValidatorProvider =
    SpeakerEnrollmentValidatorProvider._();

/// Validates enrollment audio: RMS → VAD → Whisper STT → embed.

final class SpeakerEnrollmentValidatorProvider
    extends
        $FunctionalProvider<
          SpeakerEnrollmentValidator,
          SpeakerEnrollmentValidator,
          SpeakerEnrollmentValidator
        >
    with $Provider<SpeakerEnrollmentValidator> {
  /// Validates enrollment audio: RMS → VAD → Whisper STT → embed.
  SpeakerEnrollmentValidatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakerEnrollmentValidatorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speakerEnrollmentValidatorHash();

  @$internal
  @override
  $ProviderElement<SpeakerEnrollmentValidator> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SpeakerEnrollmentValidator create(Ref ref) {
    return speakerEnrollmentValidator(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SpeakerEnrollmentValidator value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SpeakerEnrollmentValidator>(value),
    );
  }
}

String _$speakerEnrollmentValidatorHash() =>
    r'b233f284e15643fe11e07d512143173bbb2a174a';
