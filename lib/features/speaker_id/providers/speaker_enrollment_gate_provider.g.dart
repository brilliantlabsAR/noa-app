// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'speaker_enrollment_gate_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// True when speaker enrollment is not blocking the connect session.

@ProviderFor(speakerEnrollmentSettled)
final speakerEnrollmentSettledProvider = SpeakerEnrollmentSettledProvider._();

/// True when speaker enrollment is not blocking the connect session.

final class SpeakerEnrollmentSettledProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// True when speaker enrollment is not blocking the connect session.
  SpeakerEnrollmentSettledProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakerEnrollmentSettledProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speakerEnrollmentSettledHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return speakerEnrollmentSettled(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$speakerEnrollmentSettledHash() =>
    r'f538b645b1cab1000bc5caf4df0c92ccdb4d968b';

/// Blocks the audio pipeline until mandatory speaker enrollment completes.

@ProviderFor(SpeakerEnrollmentGate)
final speakerEnrollmentGateProvider = SpeakerEnrollmentGateProvider._();

/// Blocks the audio pipeline until mandatory speaker enrollment completes.
final class SpeakerEnrollmentGateProvider
    extends $NotifierProvider<SpeakerEnrollmentGate, bool> {
  /// Blocks the audio pipeline until mandatory speaker enrollment completes.
  SpeakerEnrollmentGateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakerEnrollmentGateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$speakerEnrollmentGateHash();

  @$internal
  @override
  SpeakerEnrollmentGate create() => SpeakerEnrollmentGate();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$speakerEnrollmentGateHash() =>
    r'1ba759c8d85f461ef270f6e8a4650117579c4ebc';

/// Blocks the audio pipeline until mandatory speaker enrollment completes.

abstract class _$SpeakerEnrollmentGate extends $Notifier<bool> {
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

/// Whether connect UI should treat speaker enrollment as a blocking phase.

@ProviderFor(isSpeakerEnrollmentBlocking)
final isSpeakerEnrollmentBlockingProvider =
    IsSpeakerEnrollmentBlockingProvider._();

/// Whether connect UI should treat speaker enrollment as a blocking phase.

final class IsSpeakerEnrollmentBlockingProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether connect UI should treat speaker enrollment as a blocking phase.
  IsSpeakerEnrollmentBlockingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isSpeakerEnrollmentBlockingProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$isSpeakerEnrollmentBlockingHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isSpeakerEnrollmentBlocking(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isSpeakerEnrollmentBlockingHash() =>
    r'32a87254fe0ef93967feaf0a8f64327824a135da';
