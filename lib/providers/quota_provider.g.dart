// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'quota_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(QuotaNotifier)
final quotaNotifierProvider = QuotaNotifierProvider._();

final class QuotaNotifierProvider
    extends $NotifierProvider<QuotaNotifier, QuotaState> {
  QuotaNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'quotaNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$quotaNotifierHash();

  @$internal
  @override
  QuotaNotifier create() => QuotaNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(QuotaState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<QuotaState>(value),
    );
  }
}

String _$quotaNotifierHash() => r'23793d39cba517ce05a283e8c37aeb75ea0ad928';

abstract class _$QuotaNotifier extends $Notifier<QuotaState> {
  QuotaState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<QuotaState, QuotaState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<QuotaState, QuotaState>,
              QuotaState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
