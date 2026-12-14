// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_message_router.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Single dispatch entry for FCM foreground, WebSocket, and FCM tap payloads.

@ProviderFor(appMessageRouter)
final appMessageRouterProvider = AppMessageRouterProvider._();

/// Single dispatch entry for FCM foreground, WebSocket, and FCM tap payloads.

final class AppMessageRouterProvider
    extends
        $FunctionalProvider<
          AppMessageRouter,
          AppMessageRouter,
          AppMessageRouter
        >
    with $Provider<AppMessageRouter> {
  /// Single dispatch entry for FCM foreground, WebSocket, and FCM tap payloads.
  AppMessageRouterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appMessageRouterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appMessageRouterHash();

  @$internal
  @override
  $ProviderElement<AppMessageRouter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AppMessageRouter create(Ref ref) {
    return appMessageRouter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppMessageRouter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppMessageRouter>(value),
    );
  }
}

String _$appMessageRouterHash() => r'd50ad52e7b9d24a5522603bc9f62a9496fa4c120';
