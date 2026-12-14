// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'push_token_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Thin adapter that forwards push-notification lifecycle calls to [FcmService].

@ProviderFor(PushTokenService)
final pushTokenServiceProvider = PushTokenServiceProvider._();

/// Thin adapter that forwards push-notification lifecycle calls to [FcmService].
final class PushTokenServiceProvider
    extends $NotifierProvider<PushTokenService, void> {
  /// Thin adapter that forwards push-notification lifecycle calls to [FcmService].
  PushTokenServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushTokenServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushTokenServiceHash();

  @$internal
  @override
  PushTokenService create() => PushTokenService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$pushTokenServiceHash() => r'214c889868af28666a053713130809e13d81d4c3';

/// Thin adapter that forwards push-notification lifecycle calls to [FcmService].

abstract class _$PushTokenService extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
