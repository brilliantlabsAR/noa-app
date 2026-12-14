// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vas_mode_override_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Persistent Riverpod notifier for the Developer Tools voice-pipeline
/// override (Auto / Hybrid / Full On-Device).
///
/// Reads from [UserPrefs.vasModeOverride] on first build and keeps
/// [VasCapability.setModeOverride] in sync whenever the value changes.
///
/// **Changing the override is only allowed while no device is connected**
/// (same rule as the On-Device Models toggle — the UI enforces this), so
/// running models never need mid-session teardown. The next session join
/// resolves `VoiceSessionMode` through the overridden capability gates.

@ProviderFor(VasModeOverrideNotifier)
final vasModeOverrideNotifierProvider = VasModeOverrideNotifierProvider._();

/// Persistent Riverpod notifier for the Developer Tools voice-pipeline
/// override (Auto / Hybrid / Full On-Device).
///
/// Reads from [UserPrefs.vasModeOverride] on first build and keeps
/// [VasCapability.setModeOverride] in sync whenever the value changes.
///
/// **Changing the override is only allowed while no device is connected**
/// (same rule as the On-Device Models toggle — the UI enforces this), so
/// running models never need mid-session teardown. The next session join
/// resolves `VoiceSessionMode` through the overridden capability gates.
final class VasModeOverrideNotifierProvider
    extends $NotifierProvider<VasModeOverrideNotifier, VasModeOverride> {
  /// Persistent Riverpod notifier for the Developer Tools voice-pipeline
  /// override (Auto / Hybrid / Full On-Device).
  ///
  /// Reads from [UserPrefs.vasModeOverride] on first build and keeps
  /// [VasCapability.setModeOverride] in sync whenever the value changes.
  ///
  /// **Changing the override is only allowed while no device is connected**
  /// (same rule as the On-Device Models toggle — the UI enforces this), so
  /// running models never need mid-session teardown. The next session join
  /// resolves `VoiceSessionMode` through the overridden capability gates.
  VasModeOverrideNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vasModeOverrideNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vasModeOverrideNotifierHash();

  @$internal
  @override
  VasModeOverrideNotifier create() => VasModeOverrideNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VasModeOverride value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VasModeOverride>(value),
    );
  }
}

String _$vasModeOverrideNotifierHash() =>
    r'a4bddbe20c159b14261b622706b8896c6ef20197';

/// Persistent Riverpod notifier for the Developer Tools voice-pipeline
/// override (Auto / Hybrid / Full On-Device).
///
/// Reads from [UserPrefs.vasModeOverride] on first build and keeps
/// [VasCapability.setModeOverride] in sync whenever the value changes.
///
/// **Changing the override is only allowed while no device is connected**
/// (same rule as the On-Device Models toggle — the UI enforces this), so
/// running models never need mid-session teardown. The next session join
/// resolves `VoiceSessionMode` through the overridden capability gates.

abstract class _$VasModeOverrideNotifier extends $Notifier<VasModeOverride> {
  VasModeOverride build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<VasModeOverride, VasModeOverride>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<VasModeOverride, VasModeOverride>,
              VasModeOverride,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
