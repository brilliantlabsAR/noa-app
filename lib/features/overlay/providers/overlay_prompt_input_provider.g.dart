// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'overlay_prompt_input_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(OverlayPromptInput)
final overlayPromptInputProvider = OverlayPromptInputProvider._();

final class OverlayPromptInputProvider
    extends $NotifierProvider<OverlayPromptInput, OverlayPromptInputState> {
  OverlayPromptInputProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'overlayPromptInputProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$overlayPromptInputHash();

  @$internal
  @override
  OverlayPromptInput create() => OverlayPromptInput();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OverlayPromptInputState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OverlayPromptInputState>(value),
    );
  }
}

String _$overlayPromptInputHash() =>
    r'072affe4b41a1518bc50a42d4731190243d353b4';

abstract class _$OverlayPromptInput extends $Notifier<OverlayPromptInputState> {
  OverlayPromptInputState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<OverlayPromptInputState, OverlayPromptInputState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OverlayPromptInputState, OverlayPromptInputState>,
              OverlayPromptInputState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
