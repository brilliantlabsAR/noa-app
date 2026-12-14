// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'livekit_tools_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(LivekitToolsService)
final livekitToolsServiceProvider = LivekitToolsServiceProvider._();

final class LivekitToolsServiceProvider
    extends $NotifierProvider<LivekitToolsService, void> {
  LivekitToolsServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'livekitToolsServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$livekitToolsServiceHash();

  @$internal
  @override
  LivekitToolsService create() => LivekitToolsService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$livekitToolsServiceHash() =>
    r'461569a5393cd1f3ca84ca34714c1815388b7ac4';

abstract class _$LivekitToolsService extends $Notifier<void> {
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
