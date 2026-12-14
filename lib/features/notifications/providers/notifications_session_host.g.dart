// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'notifications_session_host.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Keeps [notificationsListProvider] alive and loads inbox once per login.

@ProviderFor(notificationsSessionHost)
final notificationsSessionHostProvider = NotificationsSessionHostProvider._();

/// Keeps [notificationsListProvider] alive and loads inbox once per login.

final class NotificationsSessionHostProvider
    extends $FunctionalProvider<void, void, void>
    with $Provider<void> {
  /// Keeps [notificationsListProvider] alive and loads inbox once per login.
  NotificationsSessionHostProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'notificationsSessionHostProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$notificationsSessionHostHash();

  @$internal
  @override
  $ProviderElement<void> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  void create(Ref ref) {
    return notificationsSessionHost(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$notificationsSessionHostHash() =>
    r'6046eefaecec087e05566afa9a7ddddc049e7e20';
