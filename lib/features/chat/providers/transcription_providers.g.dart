// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'transcription_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(TranscriptionUiState)
final transcriptionUiStateProvider = TranscriptionUiStateProvider._();

final class TranscriptionUiStateProvider
    extends $NotifierProvider<TranscriptionUiState, TranscriptionUi> {
  TranscriptionUiStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transcriptionUiStateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transcriptionUiStateHash();

  @$internal
  @override
  TranscriptionUiState create() => TranscriptionUiState();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TranscriptionUi value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TranscriptionUi>(value),
    );
  }
}

String _$transcriptionUiStateHash() =>
    r'97e1bc88e62b99fff053bc2b9268dd5a93463c27';

abstract class _$TranscriptionUiState extends $Notifier<TranscriptionUi> {
  TranscriptionUi build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<TranscriptionUi, TranscriptionUi>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<TranscriptionUi, TranscriptionUi>,
              TranscriptionUi,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(TranscriptionIndex)
final transcriptionIndexProvider = TranscriptionIndexProvider._();

final class TranscriptionIndexProvider
    extends $AsyncNotifierProvider<TranscriptionIndex, List<String>> {
  TranscriptionIndexProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'transcriptionIndexProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$transcriptionIndexHash();

  @$internal
  @override
  TranscriptionIndex create() => TranscriptionIndex();
}

String _$transcriptionIndexHash() =>
    r'8e3fc3548267b39e3398c3bc20052f336dd5ca60';

abstract class _$TranscriptionIndex extends $AsyncNotifier<List<String>> {
  FutureOr<List<String>> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<List<String>>, List<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<List<String>>, List<String>>,
              AsyncValue<List<String>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(TranscriptionSession)
final transcriptionSessionProvider = TranscriptionSessionFamily._();

final class TranscriptionSessionProvider
    extends $AsyncNotifierProvider<TranscriptionSession, SessionLog?> {
  TranscriptionSessionProvider._({
    required TranscriptionSessionFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'transcriptionSessionProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$transcriptionSessionHash();

  @override
  String toString() {
    return r'transcriptionSessionProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  TranscriptionSession create() => TranscriptionSession();

  @override
  bool operator ==(Object other) {
    return other is TranscriptionSessionProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$transcriptionSessionHash() =>
    r'71ea9e942d9d32b700c2854a7fdf0719b508a8f7';

final class TranscriptionSessionFamily extends $Family
    with
        $ClassFamilyOverride<
          TranscriptionSession,
          AsyncValue<SessionLog?>,
          SessionLog?,
          FutureOr<SessionLog?>,
          String
        > {
  TranscriptionSessionFamily._()
    : super(
        retry: null,
        name: r'transcriptionSessionProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  TranscriptionSessionProvider call(String id) =>
      TranscriptionSessionProvider._(argument: id, from: this);

  @override
  String toString() => r'transcriptionSessionProvider';
}

abstract class _$TranscriptionSession extends $AsyncNotifier<SessionLog?> {
  late final _$args = ref.$arg as String;
  String get id => _$args;

  FutureOr<SessionLog?> build(String id);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<SessionLog?>, SessionLog?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<SessionLog?>, SessionLog?>,
              AsyncValue<SessionLog?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
