// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_overlay_manager.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(activeOverlayKind)
final activeOverlayKindProvider = ActiveOverlayKindProvider._();

final class ActiveOverlayKindProvider
    extends
        $FunctionalProvider<
          ActiveOverlayKind,
          ActiveOverlayKind,
          ActiveOverlayKind
        >
    with $Provider<ActiveOverlayKind> {
  ActiveOverlayKindProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeOverlayKindProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeOverlayKindHash();

  @$internal
  @override
  $ProviderElement<ActiveOverlayKind> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ActiveOverlayKind create(Ref ref) {
    return activeOverlayKind(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActiveOverlayKind value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActiveOverlayKind>(value),
    );
  }
}

String _$activeOverlayKindHash() => r'c3e0a1c24b3bf2be27d580a13bb42a8d4ce6e1bc';

/// Single source of truth for whether ANY interactive overlay is active.
///
/// VAS and LiveKit should watch only this provider — adding a new overlay type
/// only requires updating [activeOverlayKindProvider], not every consumer.
///
/// `true`  → at least one overlay (encounter / genesis / mini-app) is active.
/// `false` → all overlays are idle; normal voice pipeline can resume.

@ProviderFor(appOverlayManager)
final appOverlayManagerProvider = AppOverlayManagerProvider._();

/// Single source of truth for whether ANY interactive overlay is active.
///
/// VAS and LiveKit should watch only this provider — adding a new overlay type
/// only requires updating [activeOverlayKindProvider], not every consumer.
///
/// `true`  → at least one overlay (encounter / genesis / mini-app) is active.
/// `false` → all overlays are idle; normal voice pipeline can resume.

final class AppOverlayManagerProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Single source of truth for whether ANY interactive overlay is active.
  ///
  /// VAS and LiveKit should watch only this provider — adding a new overlay type
  /// only requires updating [activeOverlayKindProvider], not every consumer.
  ///
  /// `true`  → at least one overlay (encounter / genesis / mini-app) is active.
  /// `false` → all overlays are idle; normal voice pipeline can resume.
  AppOverlayManagerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appOverlayManagerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appOverlayManagerHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return appOverlayManager(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$appOverlayManagerHash() => r'd51244250f2428895375a7efa01c1c845989b6d8';

/// Whether the active overlay is mid-action and must not be closed under
/// the user. Watches only the active kind's fields. `false` when nothing is
/// open or the open overlay is just sitting there (a card).

@ProviderFor(activeOverlayBusy)
final activeOverlayBusyProvider = ActiveOverlayBusyProvider._();

/// Whether the active overlay is mid-action and must not be closed under
/// the user. Watches only the active kind's fields. `false` when nothing is
/// open or the open overlay is just sitting there (a card).

final class ActiveOverlayBusyProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the active overlay is mid-action and must not be closed under
  /// the user. Watches only the active kind's fields. `false` when nothing is
  /// open or the open overlay is just sitting there (a card).
  ActiveOverlayBusyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeOverlayBusyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeOverlayBusyHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return activeOverlayBusy(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$activeOverlayBusyHash() => r'06c71f069eda066ee270b973a8ca770b7442a826';
