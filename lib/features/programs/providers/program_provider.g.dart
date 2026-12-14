// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'program_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ProgramsNotifier)
final programsNotifierProvider = ProgramsNotifierProvider._();

final class ProgramsNotifierProvider
    extends $NotifierProvider<ProgramsNotifier, ProgramsState> {
  ProgramsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'programsNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$programsNotifierHash();

  @$internal
  @override
  ProgramsNotifier create() => ProgramsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ProgramsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ProgramsState>(value),
    );
  }
}

String _$programsNotifierHash() => r'6a362a4bf43d545a1d52c5bb6c2fc9570a226110';

abstract class _$ProgramsNotifier extends $Notifier<ProgramsState> {
  ProgramsState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<ProgramsState, ProgramsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ProgramsState, ProgramsState>,
              ProgramsState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
