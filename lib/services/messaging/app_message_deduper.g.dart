// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_message_deduper.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Prevents duplicate handling when the same event arrives over WebSocket and FCM.

@ProviderFor(appMessageDeduper)
final appMessageDeduperProvider = AppMessageDeduperProvider._();

/// Prevents duplicate handling when the same event arrives over WebSocket and FCM.

final class AppMessageDeduperProvider
    extends
        $FunctionalProvider<
          AppMessageDeduper,
          AppMessageDeduper,
          AppMessageDeduper
        >
    with $Provider<AppMessageDeduper> {
  /// Prevents duplicate handling when the same event arrives over WebSocket and FCM.
  AppMessageDeduperProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appMessageDeduperProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appMessageDeduperHash();

  @$internal
  @override
  $ProviderElement<AppMessageDeduper> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AppMessageDeduper create(Ref ref) {
    return appMessageDeduper(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AppMessageDeduper value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AppMessageDeduper>(value),
    );
  }
}

String _$appMessageDeduperHash() => r'96fb17838b12cd8300ec17aaccd0f918c4e55e5f';
