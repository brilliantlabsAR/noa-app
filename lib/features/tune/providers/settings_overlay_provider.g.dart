// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'settings_overlay_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Tracks whether the /tune settings overlay is currently open.

@ProviderFor(SettingsOverlayOpen)
final settingsOverlayOpenProvider = SettingsOverlayOpenProvider._();

/// Tracks whether the /tune settings overlay is currently open.
final class SettingsOverlayOpenProvider
    extends $NotifierProvider<SettingsOverlayOpen, bool> {
  /// Tracks whether the /tune settings overlay is currently open.
  SettingsOverlayOpenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'settingsOverlayOpenProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$settingsOverlayOpenHash();

  @$internal
  @override
  SettingsOverlayOpen create() => SettingsOverlayOpen();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$settingsOverlayOpenHash() =>
    r'a240cca9d113a0db3a69c4ed8c11a8acb26954db';

/// Tracks whether the /tune settings overlay is currently open.

abstract class _$SettingsOverlayOpen extends $Notifier<bool> {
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
