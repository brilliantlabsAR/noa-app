// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_suggestions_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(AiSuggestions)
final aiSuggestionsProvider = AiSuggestionsFamily._();

final class AiSuggestionsProvider
    extends $NotifierProvider<AiSuggestions, List<AiSuggestion>> {
  AiSuggestionsProvider._({
    required AiSuggestionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'aiSuggestionsProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$aiSuggestionsHash();

  @override
  String toString() {
    return r'aiSuggestionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  AiSuggestions create() => AiSuggestions();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<AiSuggestion> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<AiSuggestion>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AiSuggestionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$aiSuggestionsHash() => r'98e91edd4734d4849330a3a313b83ba312d780ab';

final class AiSuggestionsFamily extends $Family
    with
        $ClassFamilyOverride<
          AiSuggestions,
          List<AiSuggestion>,
          List<AiSuggestion>,
          List<AiSuggestion>,
          String
        > {
  AiSuggestionsFamily._()
    : super(
        retry: null,
        name: r'aiSuggestionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  AiSuggestionsProvider call(String programId) =>
      AiSuggestionsProvider._(argument: programId, from: this);

  @override
  String toString() => r'aiSuggestionsProvider';
}

abstract class _$AiSuggestions extends $Notifier<List<AiSuggestion>> {
  late final _$args = ref.$arg as String;
  String get programId => _$args;

  List<AiSuggestion> build(String programId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<List<AiSuggestion>, List<AiSuggestion>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<List<AiSuggestion>, List<AiSuggestion>>,
              List<AiSuggestion>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
