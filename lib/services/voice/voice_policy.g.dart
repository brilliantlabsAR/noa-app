// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'voice_policy.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Single long-lived provider aggregating local voice policy inputs.

@ProviderFor(voicePolicy)
final voicePolicyProvider = VoicePolicyProvider._();

/// Single long-lived provider aggregating local voice policy inputs.

final class VoicePolicyProvider
    extends $FunctionalProvider<VoicePolicy, VoicePolicy, VoicePolicy>
    with $Provider<VoicePolicy> {
  /// Single long-lived provider aggregating local voice policy inputs.
  VoicePolicyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'voicePolicyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$voicePolicyHash();

  @$internal
  @override
  $ProviderElement<VoicePolicy> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VoicePolicy create(Ref ref) {
    return voicePolicy(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VoicePolicy value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VoicePolicy>(value),
    );
  }
}

String _$voicePolicyHash() => r'3324a747cd122b39ed3b06a8bb46b8d3550d8d3c';
