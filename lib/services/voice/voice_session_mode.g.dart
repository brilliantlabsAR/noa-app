// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice_session_mode.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The resolved [VoiceSessionMode] of the current LiveKit session.
///
/// Dependents rebuild only when the mode itself changes (enum equality via
/// updateShouldNotify) — session join / device re-bind.

@ProviderFor(voiceSessionMode)
final voiceSessionModeProvider = VoiceSessionModeProvider._();

/// The resolved [VoiceSessionMode] of the current LiveKit session.
///
/// Dependents rebuild only when the mode itself changes (enum equality via
/// updateShouldNotify) — session join / device re-bind.

final class VoiceSessionModeProvider
    extends
        $FunctionalProvider<
          VoiceSessionMode,
          VoiceSessionMode,
          VoiceSessionMode
        >
    with $Provider<VoiceSessionMode> {
  /// The resolved [VoiceSessionMode] of the current LiveKit session.
  ///
  /// Dependents rebuild only when the mode itself changes (enum equality via
  /// updateShouldNotify) — session join / device re-bind.
  VoiceSessionModeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'voiceSessionModeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$voiceSessionModeHash();

  @$internal
  @override
  $ProviderElement<VoiceSessionMode> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VoiceSessionMode create(Ref ref) {
    return voiceSessionMode(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VoiceSessionMode value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VoiceSessionMode>(value),
    );
  }
}

String _$voiceSessionModeHash() => r'dfbbe08117b8e26edffc525affc2c3c59a51d97a';
