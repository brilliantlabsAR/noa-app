// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'permission_consent_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// In-app pre-consent sheet — records user intent before any OS permission rain.

@ProviderFor(PermissionConsentNotifier)
final permissionConsentNotifierProvider = PermissionConsentNotifierProvider._();

/// In-app pre-consent sheet — records user intent before any OS permission rain.
final class PermissionConsentNotifierProvider
    extends
        $NotifierProvider<PermissionConsentNotifier, PermissionConsentState> {
  /// In-app pre-consent sheet — records user intent before any OS permission rain.
  PermissionConsentNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'permissionConsentNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$permissionConsentNotifierHash();

  @$internal
  @override
  PermissionConsentNotifier create() => PermissionConsentNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PermissionConsentState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PermissionConsentState>(value),
    );
  }
}

String _$permissionConsentNotifierHash() =>
    r'e0700f100cd9fcc7c84a732010b951731bc73ba4';

/// In-app pre-consent sheet — records user intent before any OS permission rain.

abstract class _$PermissionConsentNotifier
    extends $Notifier<PermissionConsentState> {
  PermissionConsentState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<PermissionConsentState, PermissionConsentState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<PermissionConsentState, PermissionConsentState>,
              PermissionConsentState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
