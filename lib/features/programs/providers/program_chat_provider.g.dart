// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'program_chat_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProgramChatContext)
final programChatContextProvider = ProgramChatContextProvider._();

final class ProgramChatContextProvider
    extends $NotifierProvider<ProgramChatContext, String?> {
  ProgramChatContextProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'programChatContextProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$programChatContextHash();

  @$internal
  @override
  ProgramChatContext create() => ProgramChatContext();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$programChatContextHash() =>
    r'f18f66865a0b736a74a8706654f666f1683f7e98';

abstract class _$ProgramChatContext extends $Notifier<String?> {
  String? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<String?, String?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<String?, String?>,
              String?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
